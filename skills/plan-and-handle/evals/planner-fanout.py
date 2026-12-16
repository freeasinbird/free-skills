"""Compare plan-and-handle planner fan-out with pressure-aware alternatives.

The README in this directory explains the method, the measured and simulated
parts, and how to rerun the comparison.
"""

import argparse
from dataclasses import dataclass, replace
import hashlib
import json
import multiprocessing as mp
import os
from pathlib import Path
import queue
import random
import statistics
import sys
import tempfile
import time
from typing import Dict, List, Optional, Sequence, Tuple

STARTABLE = "startable"
NOT_STARTABLE = ("blocked", "held", "planning-blocked")
DEFAULT_MACHINE = "default"
TICK_S = 0.1
PRESSURE_WINDOW_S = 0.5
PROBE_INTERVAL_S = 0.02
PROBE_HASHES = 200
CALIBRATE_S = 1.5
WARMUP_S = 1.0
PROBE_BYTES = bytes(range(256)) * 1024
DATA_FILES = 16
DATA_RECORDS = 2500


@dataclass(frozen=True)
class Unit:
    id: int
    outcome: str = STARTABLE
    preplanned: bool = False


@dataclass(frozen=True)
class Policy:
    name: str
    defer_ratio: Optional[float] = None
    defer_confirm: int = 2
    remote_machines: Tuple[str, ...] = ()


@dataclass(frozen=True)
class Limits:
    window: int = 3
    delegate_limit: Optional[int] = None


class Controller:
    def __init__(self, units, policy, limits, prior_readings=()):
        self.units = {unit.id: unit for unit in units}
        self.order = [unit.id for unit in units]
        self.policy = policy
        self.limits = limits
        self.unplanned = [unit.id for unit in units if not unit.preplanned]
        self.planning: Dict[int, str] = {}
        self.queue = [
            unit.id for unit in units if unit.preplanned and unit.outcome == STARTABLE
        ]
        self.implementing = set()
        self.recent = list(prior_readings)[-policy.defer_confirm :]
        self.deferring = False
        self.log: List[Tuple[float, str, int, str]] = []

    @property
    def planning_done(self):
        return not self.unplanned and not self.planning

    def step(self, now, reading, planned=(), implemented=()):
        for unit, outcome in planned:
            self.planning.pop(unit)
            self.log.append((now, "report", unit, outcome))
            if outcome == STARTABLE:
                self.queue.append(unit)
        for unit in implemented:
            self.implementing.remove(unit)
            self.log.append((now, "implement-end", unit, ""))
        self.queue.sort(key=self.order.index)
        self.recent = (self.recent + [reading])[-self.policy.defer_confirm :]
        actions = []
        while self.unplanned and self.planner_slot_free():
            if self.pressure_demonstrated() and self.planning:
                if not self.deferring:
                    self.deferring = True
                    self.log.append((now, "defer", self.unplanned[0], ""))
                break
            if self.deferring:
                self.deferring = False
                self.log.append((now, "resume", self.unplanned[0], ""))
            unit = self.unplanned.pop(0)
            machine = self.place()
            self.planning[unit] = machine
            self.log.append((now, "plan-start", unit, machine))
            actions.append(("plan", unit, machine))
        while self.queue and len(self.implementing) < self.limits.window:
            unit = self.queue.pop(0)
            self.implementing.add(unit)
            self.log.append((now, "implement", unit, DEFAULT_MACHINE))
            actions.append(("implement", unit, DEFAULT_MACHINE))
        return actions

    def planner_slot_free(self):
        limit = self.limits.delegate_limit
        return limit is None or len(self.planning) < limit

    def pressure_demonstrated(self):
        ratio = self.policy.defer_ratio
        return (
            ratio is not None
            and len(self.recent) == self.policy.defer_confirm
            and all(reading is not None and reading >= ratio for reading in self.recent)
        )

    def place(self):
        machines = (DEFAULT_MACHINE,) + self.policy.remote_machines
        running = list(self.planning.values())
        return min(machines, key=lambda machine: (running.count(machine), machines.index(machine)))


def timeline(log):
    def first(kind, keep=lambda detail: True):
        times = [t for t, k, _, detail in log if k == kind and keep(detail)]
        return min(times) if times else None

    reports = [t for t, k, _, _ in log if k == "report"]
    starts = [t for t, k, _, _ in log if k == "plan-start"]
    return {
        "last_planner_start_s": max(starts) if starts else None,
        "first_actionable_s": first("report", lambda outcome: outcome == STARTABLE),
        "planning_done_s": max(reports) if reports else None,
        "first_implementation_s": first("implement"),
    }


def violations(log, units, limits):
    found = []
    by_id = {unit.id: unit for unit in units}
    starts = [unit for _, kind, unit, _ in log if kind == "plan-start"]
    reports = {unit: outcome for _, kind, unit, outcome in log if kind == "report"}
    launches = [unit for _, kind, unit, _ in log if kind == "implement"]
    for unit in units:
        expected = 0 if unit.preplanned else 1
        if starts.count(unit.id) != expected:
            found.append(f"unit {unit.id} planner started {starts.count(unit.id)} times")
    if len(launches) != len(set(launches)):
        found.append("a unit launched twice")
    for unit in launches:
        startable = by_id[unit].outcome == STARTABLE
        reported = by_id[unit].preplanned or reports.get(unit) == STARTABLE
        if not (startable and reported):
            found.append(f"unit {unit} launched without a startable plan")
    planning = implementing = 0
    for _, kind, unit, _ in log:
        planning += {"plan-start": 1, "report": -1}.get(kind, 0)
        implementing += {"implement": 1, "implement-end": -1}.get(kind, 0)
        if limits.delegate_limit is not None and planning > limits.delegate_limit:
            found.append(f"{planning} planners exceeded delegate limit")
        if implementing > limits.window:
            found.append(f"{implementing} implementers exceeded window {limits.window}")
    return found


def simulate(units, policy, limits, durations, reading_at, prior=(), impl_s=None, overhead=0):
    ctrl = Controller(units, policy, limits, prior)
    planners: Dict[int, int] = {}
    implementers: Dict[int, int] = {}
    for now in range(10_000):
        done = sorted(unit for unit, end in planners.items() if end <= now)
        ended = sorted(unit for unit, end in implementers.items() if end <= now)
        for unit in done:
            del planners[unit]
        for unit in ended:
            del implementers[unit]
        planned = [(unit, ctrl.units[unit].outcome) for unit in done]
        for kind, unit, machine in ctrl.step(now, reading_at(now), planned, ended):
            if kind == "plan":
                extra = overhead if machine != DEFAULT_MACHINE else 0
                planners[unit] = now + durations[unit] + extra
            elif impl_s is not None:
                implementers[unit] = now + impl_s
        if ctrl.planning_done and not implementers:
            return ctrl
    raise RuntimeError("simulation did not settle")


BURST = Policy("burst")
DEFER = Policy("defer", defer_ratio=2.0)
SPREAD = Policy("spread", remote_machines=("second",))


def starts(ctrl):
    return [(t, unit, machine) for t, kind, unit, machine in ctrl.log if kind == "plan-start"]


def check_scenarios():
    results = []

    def check(name, condition, ctrl=None, units=(), limits=Limits()):
        problems = [] if condition else ["expectation failed"]
        if ctrl is not None:
            problems += violations(ctrl.log, units, limits)
        results.append((name, problems))

    idle = lambda now: 1.0
    eight = [Unit(i) for i in range(1, 9)]
    flat = {unit.id: 5 for unit in eight}
    for policy in (BURST, DEFER, SPREAD):
        ctrl = simulate(eight, policy, Limits(window=3), flat, idle, prior=(1.0, 1.0), impl_s=4)
        check(
            f"idle-burst-over-window/{policy.name}",
            all(t == 0 for t, _, _ in starts(ctrl)) and len(starts(ctrl)) == 8,
            ctrl, eight, Limits(window=3),
        )

    capped = Limits(window=3, delegate_limit=3)
    staggered = {unit.id: 3 + unit.id for unit in eight}
    ctrl = simulate(eight, BURST, capped, staggered, idle)
    report_times = {t for t, kind, _, _ in ctrl.log if kind == "report"}
    later = [t for t, _, _ in starts(ctrl) if t > 0]
    check(
        "delegate-limit-binds",
        len(later) == 5 and all(t in report_times for t in later),
        ctrl, eight, capped,
    )

    ctrl = simulate(eight, DEFER, Limits(), flat, lambda now: None, prior=(None, None))
    check(
        "missing-readings-start-at-once",
        all(t == 0 for t, _, _ in starts(ctrl)) and not any(k == "defer" for _, k, _, _ in ctrl.log),
        ctrl, eight,
    )

    slow_provider = {unit.id: 40 for unit in eight}
    ctrl = simulate(eight, DEFER, capped, slow_provider, idle, prior=(1.0, 1.0))
    check(
        "provider-only-delay-not-pressure",
        [t for t, _, _ in starts(ctrl)] == [0, 0, 0, 40, 40, 40, 80, 80]
        and not any(k == "defer" for _, k, _, _ in ctrl.log),
        ctrl, eight, capped,
    )

    six = [Unit(i) for i in range(1, 7)]
    contended_then_clear = lambda now: 3.0 if now < 10 else 1.0
    ctrl = simulate(six, DEFER, Limits(), {u.id: 20 for u in six}, contended_then_clear, prior=(3.0, 3.0))
    early = [unit for t, unit, _ in starts(ctrl) if t < 10]
    resumed = [unit for t, unit, _ in starts(ctrl) if t == 10]
    check(
        "pressure-clears-resumes-queued",
        early == [1] and resumed == [2, 3, 4, 5, 6],
        ctrl, six,
    )

    burst = simulate(eight, BURST, Limits(), flat, idle)
    lone = simulate(eight, replace(SPREAD, remote_machines=()), Limits(), flat, idle)
    check("single-eligible-machine-matches-burst", starts(burst) == starts(lone), lone, eight)

    ctrl = simulate(eight, SPREAD, Limits(), flat, idle, overhead=2)
    machines = [machine for _, _, machine in starts(ctrl)]
    check(
        "spread-starts-at-once-on-both",
        all(t == 0 for t, _, _ in starts(ctrl)) and machines.count("second") == 4,
        ctrl, eight,
    )

    mixed = [Unit(1), Unit(2, preplanned=True)]
    one = Limits(window=1)
    ctrl = simulate(mixed, BURST, one, {1: 5}, idle, impl_s=3)
    launches = [(t, unit) for t, kind, unit, _ in ctrl.log if kind == "implement"]
    check("preplanned-launches-before-new-plan", launches[0] == (0, 2), ctrl, mixed, one)

    outcomes = [Unit(1, "held"), Unit(2, "blocked"), Unit(3, "planning-blocked"), Unit(4)]
    ctrl = simulate(outcomes, BURST, Limits(), {1: 1, 2: 2, 3: 3, 4: 6}, idle)
    launched = [unit for _, kind, unit, _ in ctrl.log if kind == "implement"]
    check(
        "held-result-first-is-not-actionable",
        timeline(ctrl.log)["first_actionable_s"] == 6 and launched == [4],
        ctrl, outcomes,
    )

    five = [Unit(i) for i in range(1, 6)]
    two = Limits(window=2)
    ctrl = simulate(five, BURST, two, {1: 1, 2: 2, 3: 3, 4: 4, 5: 5}, idle, impl_s=10)
    third = [t for t, kind, unit, _ in ctrl.log if kind == "implement" and unit == 3]
    first_end = [t for t, kind, unit, _ in ctrl.log if kind == "implement-end" and unit == 1]
    every = [unit for _, kind, unit, _ in ctrl.log if kind == "implement"]
    check("window-refills-on-slot-free", third == first_end and every == [1, 2, 3, 4, 5], ctrl, five, two)
    return results


def synthetic_records(rng, count):
    return [
        {
            "id": index,
            "name": f"record-{index}",
            "values": [rng.randint(0, 10_000) for _ in range(8)],
            "tags": [f"tag-{rng.randint(0, 50)}" for _ in range(3)],
        }
        for index in range(count)
    ]


def write_data(directory, seed):
    rng = random.Random(seed)
    paths = []
    for index in range(DATA_FILES):
        path = Path(directory) / f"data-{index}.json"
        path.write_text(json.dumps(synthetic_records(rng, DATA_RECORDS)))
        paths.append(str(path))
    return paths


def local_iteration(paths, index):
    records = json.loads(Path(paths[index % len(paths)]).read_text())
    ordered = sorted(records, key=lambda record: (record["tags"][0], -sum(record["values"])))
    return ordered[0]["id"]


def probe_once():
    start = time.perf_counter()
    for _ in range(PROBE_HASHES):
        hashlib.sha256(PROBE_BYTES).digest()
    return time.perf_counter() - start


def probe_loop(stop, samples):
    while not stop.is_set():
        latency = probe_once()
        samples.put((time.time(), latency))
        time.sleep(PROBE_INTERVAL_S)


def compete_loop(stop, paths):
    index = 0
    while not stop.is_set():
        local_iteration(paths, index)
        index += 1


def planner_loop(unit, outcome, work, remote, local_s, overhead_s, paths, provider, results):
    turns, provider_s, iterations = work
    stats = {"provider_queue_s": 0.0, "provider_s": 0.0, "local_wall_s": 0.0, "local_cpu_s": 0.0}
    if remote:
        time.sleep(overhead_s)
    for turn in range(turns):
        waited = time.monotonic()
        if provider is not None:
            provider.acquire()
        stats["provider_queue_s"] += time.monotonic() - waited
        time.sleep(provider_s)
        if provider is not None:
            provider.release()
        stats["provider_s"] += provider_s
        if remote:
            time.sleep(local_s * iterations)
            continue
        wall, cpu = time.perf_counter(), time.process_time()
        for index in range(iterations):
            local_iteration(paths, unit + turn + index)
        stats["local_wall_s"] += time.perf_counter() - wall
        stats["local_cpu_s"] += time.process_time() - cpu
    results.put((unit, outcome, remote, stats))


@dataclass(frozen=True)
class Config:
    name: str
    units: int
    competitors: int = 0
    delegate_limit: Optional[int] = None
    provider_limit: Optional[int] = None
    turns: int = 4
    provider_s: float = 0.4
    iterations: int = 6


def configs(cpus):
    heavy = dict(provider_s=0.05, iterations=24)
    return [
        Config("small-idle", 3),
        Config("small-contended", 3, competitors=cpus),
        Config("large-idle", 12),
        Config("large-contended", 12, competitors=cpus),
        Config("large-delegate-limit-4", 12, delegate_limit=4),
        Config("large-provider-limit-4", 12, provider_limit=4),
        Config("large-local-heavy", 12, **heavy),
        Config("large-local-heavy-delegate-limit-4", 12, delegate_limit=4, **heavy),
    ]


def batch_units(config):
    return [Unit(1, "held")] + [Unit(i) for i in range(2, config.units + 1)]


def batch_work(config, seed):
    rng = random.Random(f"{seed}:{config.name}")
    return {
        unit.id: (
            config.turns,
            round(config.provider_s * rng.uniform(0.8, 1.2), 3),
            max(1, round(config.iterations * rng.uniform(0.8, 1.2))),
        )
        for unit in batch_units(config)
    }


def pressure(samples, now, baseline):
    recent = [latency for at, latency in samples if now - at <= PRESSURE_WINDOW_S]
    return statistics.median(recent) / baseline if recent else None


def drain(source):
    items = []
    while True:
        try:
            items.append(source.get_nowait())
        except queue.Empty:
            return items


def measured_run(ctx, config, policy, paths, calibration, seed):
    units = batch_units(config)
    work = batch_work(config, seed)
    limits = Limits(window=3, delegate_limit=config.delegate_limit)
    stop = ctx.Event()
    samples_q = ctx.Queue()
    results_q = ctx.Queue()
    provider = ctx.BoundedSemaphore(config.provider_limit) if config.provider_limit else None
    helpers = [ctx.Process(target=probe_loop, args=(stop, samples_q))]
    helpers += [ctx.Process(target=compete_loop, args=(stop, paths)) for _ in range(config.competitors)]
    for helper in helpers:
        helper.start()
    samples: List[Tuple[float, float]] = []
    readings: List[Optional[float]] = []
    warm_until = time.time() + WARMUP_S
    while time.time() < warm_until:
        time.sleep(TICK_S)
        samples += drain(samples_q)
        readings.append(pressure(samples, time.time(), calibration["probe_s"]))
    ctrl = Controller(units, policy, limits, readings)
    planners = {}
    planner_stats = []
    start = time.time()
    while True:
        samples += drain(samples_q)
        now = time.time()
        reading = pressure(samples, now, calibration["probe_s"])
        readings.append(reading)
        planned = []
        for unit, outcome, remote, stats in drain(results_q):
            planners.pop(unit).join()
            planned.append((unit, outcome))
            planner_stats.append(dict(stats, remote=remote))
        crashed = sorted(unit for unit, process in planners.items() if process.exitcode not in (None, 0))
        if crashed:
            stop.set()
            for process in list(planners.values()) + helpers:
                process.terminate()
                process.join()
            raise RuntimeError(f"planner process for unit(s) {crashed} exited without a result")
        for kind, unit, machine in ctrl.step(now - start, reading, planned):
            if kind != "plan":
                continue
            remote = machine != DEFAULT_MACHINE
            process = ctx.Process(
                target=planner_loop,
                args=(
                    unit, ctrl.units[unit].outcome, work[unit], remote,
                    calibration["iteration_s"], calibration["overhead_s"],
                    paths, provider, results_q,
                ),
            )
            process.start()
            planners[unit] = process
        if ctrl.planning_done:
            break
        time.sleep(TICK_S)
    end = time.time()
    stop.set()
    for helper in helpers:
        helper.join()
    batch_probe = sorted(latency / calibration["probe_s"] for at, latency in samples if start <= at <= end)
    local_cpu = sum(stats["local_cpu_s"] for stats in planner_stats)
    local_wall = sum(stats["local_wall_s"] for stats in planner_stats)
    defer_times = [t for t, kind, _, _ in ctrl.log if kind == "defer"]
    resume_times = [t for t, kind, _, _ in ctrl.log if kind == "resume"]
    return dict(
        timeline(ctrl.log),
        config=config.name,
        policy=policy.name,
        violations=violations(ctrl.log, units, limits),
        probe_p50=statistics.median(batch_probe) if batch_probe else None,
        probe_p95=batch_probe[int(0.95 * (len(batch_probe) - 1))] if batch_probe else None,
        probe_samples=len(batch_probe),
        missing_readings=sum(reading is None for reading in readings),
        local_stall_ratio=local_wall / local_cpu if local_cpu else None,
        provider_queue_s=sum(stats["provider_queue_s"] for stats in planner_stats),
        deferrals=len(defer_times),
        deferred_s=sum(r - d for d, r in zip(defer_times, resume_times)),
        remote_planners=sum(stats["remote"] for stats in planner_stats),
    )


def calibrate(ctx, paths, overhead_s):
    stop = ctx.Event()
    samples_q = ctx.Queue()
    probe = ctx.Process(target=probe_loop, args=(stop, samples_q))
    probe.start()
    time.sleep(CALIBRATE_S)
    stop.set()
    probes = [latency for _, latency in drain(samples_q)]
    probe.join()
    iterations = []
    for index in range(10):
        began = time.perf_counter()
        local_iteration(paths, index)
        iterations.append(time.perf_counter() - began)
    return {
        "probe_s": statistics.median(probes),
        "iteration_s": statistics.median(iterations),
        "overhead_s": overhead_s,
    }


def policies(defer_ratio):
    return [BURST, Policy("defer", defer_ratio=defer_ratio, defer_confirm=6), SPREAD]


METRICS = [
    ("last_planner_start_s", "last start"),
    ("first_actionable_s", "first plan"),
    ("planning_done_s", "planning done"),
    ("first_implementation_s", "first impl"),
    ("probe_p50", "probe p50"),
    ("probe_p95", "probe p95"),
    ("local_stall_ratio", "stall"),
    ("provider_queue_s", "provider wait"),
    ("deferred_s", "deferred"),
    ("missing_readings", "missing readings"),
]


def spread(values: Sequence[Optional[float]]):
    present = [value for value in values if value is not None]
    if not present:
        return "absent"
    absent = len(values) - len(present)
    text = f"{statistics.median(present):.2f} [{min(present):.2f}-{max(present):.2f}]"
    return text + (f" ({absent} absent)" if absent else "")


def summarize(runs):
    lines = []
    names = list(dict.fromkeys(run["config"] for run in runs))
    for name in names:
        lines.append(f"\n{name}")
        for policy in dict.fromkeys(run["policy"] for run in runs):
            chosen = [run for run in runs if run["config"] == name and run["policy"] == policy]
            cells = [f"{label} {spread([run[key] for run in chosen])}" for key, label in METRICS]
            lines.append(f"  {policy:7} " + "; ".join(cells))
        for policy in ("defer", "spread"):
            deltas = []
            for rep in sorted({run["rep"] for run in runs}):
                pair = {
                    run["policy"]: run
                    for run in runs
                    if run["config"] == name and run["rep"] == rep
                }
                if policy in pair and pair["burst"]["planning_done_s"] is not None:
                    deltas.append(pair[policy]["planning_done_s"] - pair["burst"]["planning_done_s"])
            lines.append(f"  {policy} minus burst, planning done: {spread(deltas)}")
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--reps", type=int, default=5)
    parser.add_argument("--seed", type=int, default=653)
    parser.add_argument("--defer-ratio", type=float, default=1.5)
    parser.add_argument("--overhead", type=float, default=0.1)
    parser.add_argument("--out", type=Path)
    parser.add_argument("--check-only", action="store_true")
    args = parser.parse_args(argv)

    failed = False
    for name, problems in check_scenarios():
        failed |= bool(problems)
        print(f"{'FAIL' if problems else 'ok'}  {name}" + "".join(f"\n      {p}" for p in problems))
    if failed or args.check_only:
        return 1 if failed else 0

    ctx = mp.get_context("spawn")
    cpus = os.cpu_count() or 1
    load_before = os.getloadavg()
    out = args.out or Path(tempfile.mkdtemp(prefix="planner-fanout-")) / "runs.json"
    with tempfile.TemporaryDirectory(prefix="planner-fanout-data-") as data_dir:
        paths = write_data(data_dir, args.seed)
        calibration = calibrate(ctx, paths, args.overhead)
        plan = [
            (rep, config, policy)
            for rep in range(args.reps)
            for config in configs(cpus)
            for policy in policies(args.defer_ratio)
        ]
        rng = random.Random(args.seed)
        runs = []
        for rep in range(args.reps):
            block = [item for item in plan if item[0] == rep]
            rng.shuffle(block)
            for _, config, policy in block:
                run = measured_run(ctx, config, policy, paths, calibration, args.seed)
                run["rep"] = rep
                runs.append(run)
                print(f"rep {rep} {config.name} {policy.name}: planning done {run['planning_done_s']:.2f}s", file=sys.stderr)
    load_after = os.getloadavg()
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({"cpus": cpus, "calibration": calibration, "load": [load_before, load_after], "args": vars(args), "runs": runs}, default=str, indent=1))
    print(f"\ncpus {cpus}; probe baseline {calibration['probe_s'] * 1000:.2f} ms; "
          f"local iteration {calibration['iteration_s'] * 1000:.2f} ms; reps {args.reps}; "
          f"1-minute load {load_before[0]:.1f} before, {load_after[0]:.1f} after")
    print("cells: median [min-max] over reps; times in seconds from batch start; probe and stall are ratios")
    print(summarize(runs))
    print(f"\nraw runs: {out}")
    broken = [run for run in runs if run["violations"]]
    for run in broken:
        print(f"FAIL {run['config']} {run['policy']} rep {run['rep']}: {run['violations']}")
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
