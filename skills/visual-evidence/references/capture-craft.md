# Capture Craft

## §capture-recipe

Before capturing, write `capture-recipe.md` beside the local screenshots.
Complete the actual values for each capture so another session can reproduce
it without hidden browser state:

- **Source:** Revision and any applied patch, identified by path and digest
  or an equivalent reproducible reference.
- **Target:** Route and synthetic fixture identity or seed. Use a route
  template when the real route is private; omit private URLs and customer data.
- **Method:** Chosen capture tool and the capability that reaches this state.
- **Display:** Viewport, DPR, zoom, and theme.
- **Frame:** Crop element and padding, or the fixed rectangle's coordinates
  and dimensions.
- **Setup:** Ordered actions from a fresh session, including navigation,
  fixture selection, clicks, and readiness checks. For login, name an approved
  test-account setup by reference, never its credentials or session data.

Replay the same setup before both shots. Record each source revision and
patch separately; explain any element-size change caused by the fix.
If setup can't be replayed with the available tools, record the gap.

Keep credentials, cookies, storage dumps, private URLs, and customer data out
of the recipe. Keep it local: don't commit or post it, or attach, link, or copy
it into published evidence. `evidence.md` contains only image references and
publication-safe captions. Image review and upload authorization still follow Compose and
Attach in `SKILL.md`.

## §crop-tools

Use one crop rectangle for both images. Identical coordinates matter more than
the tool.

- **Capture first:** When element capture isn't available, capture the screen
  or window. Crop both images afterward.
- **Prefer low friction:** Use a tool that crops arbitrary rectangles and is
  already installed. An auto-mode agent can't pause for a manual system
  install.
- **Installed binaries:** Use ImageMagick
  (`magick in.png -crop WxH+X+Y +repage out.png`) or libvips
  (`vips crop in.png out.png L T W H`).
- **macOS `sips`:** It crops in place and from the center by default. Pass an
  explicit `--out` and set the origin with `--cropOffset`:
  `sips in.png -c H W --cropOffset TOP LEFT --out out.png`.
- **Avoid bare `sips -c`:** It overwrites the input with a centered crop.
- **Pillow fallback:** Install its common-platform wheel with
  `pip install pillow`. Then use
  `Image.open(p).crop((left, top, right, bottom)).save(out)`.
- **Sharp fallback:** On Node, install with
  `npm install --no-save --no-package-lock sharp`. Those flags avoid adding a
  dependency or lockfile to the reviewed change. Crop with
  `sharp(p).extract({ left, top, width, height }).toFile(out)`.
- **Restricted sandbox:** Self-installation needs network access and open
  permissions. Otherwise, use an installed tool or `capture.mjs` element
  clipping.

## §native-capture

These commands capture a native macOS app with `screencapture`. They need a
shell in the logged-in desktop session and the Screen Recording permission
for the app that hosts the shell, such as a terminal or the agent's desktop
app. The user grants a permission in System Settings. Never grant one
yourself or get past a missing one, such as by resetting or editing the
privacy database or by clicking through a permission prompt.

Prove capture works before relying on it. With the app open, take one probe
shot in a temporary directory, open it, then delete it:

```sh
screencapture -x "${TMPDIR:-/tmp}/probe.png"
```

Capture works when the image shows the app's window. For an app with no
window, such as a menu bar app, a window of any app other than the shell's
host proves the same. Capture doesn't work when the command fails or the
image lacks those windows, such as a shot of only the desktop picture and
the menu bar. macOS versions differ in which happens. When it doesn't work,
ask the user for the shots, as Native App UI in `SKILL.md` says.

- **One window:** `screencapture -x -o -l<windowid> <file>` captures that
  window alone, even when another window covers it. Prefer it: nothing else
  on the desktop gets into the file. `-o` drops the window's shadow, which
  otherwise adds a wide transparent margin. A stale id fails with "could not
  create image from window".
- **Whole screen:** `screencapture -x <file>` captures the screen, and `-x`
  skips the shutter sound. With several displays, `-D<display>` picks one; 1
  is the main display.
- **Rectangle:** Add `-R<x,y,w,h>`, in points from the main display's
  top-left corner. A Retina display writes 2 pixels per point. The file
  holds whatever sits in that rectangle, including other windows.
- **Delay:** Add `-T<seconds>` to wait before the shot.

To find a window's id and bounds, list the app's windows. This needs the
Swift toolchain from Xcode or its command line tools; without it, capture the
whole screen and crop. Replace `<AppName>` with the app's name:

```sh
swift -e 'import CoreGraphics
let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
for w in all where "\(w[kCGWindowOwnerName as String] ?? "")" == "<AppName>" {
  print(w[kCGWindowNumber as String]!, w[kCGWindowName as String] ?? "", w[kCGWindowBounds as String]!)
}'
```

Each entry gives the id, the title, and the bounds. The bounds' X, Y, Width,
and Height are the `-R` rectangle.

- **Menus and other states that close when focus moves:** The shell can't
  open them. Ask the user to open the menu when the shot starts. Then run a
  whole-screen shot with a `-T` delay long enough for them, and crop. UI
  scripting can open a menu instead, but only when the session already holds
  the Automation and Accessibility permissions.
- **Match the pair:** Keep the window's size and position, the display, and
  the light or dark appearance the same for both shots. Crop screen and
  rectangle shots of both states to one rectangle with §crop-tools.
- **Keep the rest of the desktop out:** A screen or rectangle shot also shows
  other windows, the menu bar, and notifications, and whatever sits behind a
  translucent menu shows through it. Write these shots outside the project,
  clear what's behind the subject where you can, and crop to the app. Only
  the crop goes in the project or an upload; delete the uncropped file once
  the crop exists. Every shot, a window shot included, then gets the full
  review under Compose and Attach in `SKILL.md`.

## §terminal-capture

Use project terminal-snapshot or screenshot tooling first when it exists.
Otherwise, capture terminal colors, columns, gauges, and layout by rendering
the CLI's ANSI output to HTML and screenshotting the `file://` URL with
`capture.mjs`. This path needs no desktop session or Screen Recording
permission.

- **Fix the input, width, locale, and color flags:** Run the _before_ and
  _after_ revisions on the same synthetic input with no timestamps, hostnames,
  or customer data. Prefer the CLI's own width flag; many CLIs ignore `COLUMNS`
  when stdout isn't a TTY. Under a pseudo-terminal, set its width (such as
  `stty cols 100`), and check that the _before_ and _after_ outputs wrap at the
  same width before converting. Set a UTF-8 locale (`LC_ALL=C.UTF-8` or
  `LC_ALL=en_US.UTF-8`) so block characters don't fall back to ASCII or
  substitute glyphs. Since many CLIs strip color outside a TTY, force it with
  `--color=always`, `FORCE_COLOR=1`, `CLICOLOR_FORCE=1`, or a pseudo-terminal.
- **Convert ANSI to self-contained HTML outside the project:** Write the HTML
  into a temporary or session directory, never the checkout. Include
  `<meta charset="utf-8">` so `file://` loads don't render UTF-8 block
  characters as mojibake. Set a fixed dark or light background and a monospace
  font stack covering block and box-drawing glyphs, such as Menlo, SF Mono,
  DejaVu Sans Mono, or Cascadia Mono. Set `line-height: 1` on the `pre` element
  so box-drawing and stacked block characters join across rows. Any installed
  ANSI-to-HTML converter works; a scratch script must HTML-escape `&`, `<`, and
  `>` in the text before wrapping color spans so output like `<none>` doesn't
  vanish.
- **Capture the `file://` URL with `capture.mjs`:** Wrap the rendered output in
  a container such as `#term` and size it to its content
  (`display: inline-block` or `width: max-content`). A plain block `div` or
  `pre` spans the full viewport width and adds empty background beside the
  output, whereas shrinking `#term` to fit keeps clipped shots tight and
  comparable:

  ```sh
  node <skill-dir>/capture.mjs --url "file://<scratch-dir>/after.html" \
    --out after.png --viewport 1280x720 --clip '#term' --dpr 2
  ```

- **Don't substitute a text block for color:** A pasted code block strips ANSI
  colors, so it isn't visual evidence when color is part of the change.
- **Label renderings honestly:** When the converter supplies the color palette,
  label the images as a rendering, not a terminal screenshot. Use captions such
  as "Before (ANSI-to-HTML rendering)" and "After (ANSI-to-HTML rendering)".
- **Record the setup and check every PNG:** Record the CLI command, fixture
  input, locale, width and color flags, converter, font, and `capture.mjs`
  options in the local `capture-recipe.md` (§capture-recipe). Run every PNG
  through step 6 quality checks in `SKILL.md`. Confirm that block and
  box-drawing glyphs show no missing-glyph boxes or garbled characters, and
  that box-drawing lines and stacked blocks join without gaps. Then run the
  full sensitive-data review under Compose and Attach in `SKILL.md` before any
  upload.
- **Fallback without headless Chrome or Node 22+:** If `capture.mjs` exits 69,
  render the HTML file with another headless browser or HTML renderer. If none
  is available, capture a real terminal window under Native App UI in
  `SKILL.md` or ask the user for screenshots. Never fall back to raw text for a
  color change.

## §display-layout

Choose the layout from each saved file's pixel width.

- **Use file pixels:** Don't use the element's logical width. A 2x-DPR capture
  doubles the file width, and GitHub sizes images from file pixels.
- **Pair narrow images:** Use a two-column GFM table when each file is roughly
  600px wide or less. Each cell gets about half of the 830px PR body.

  ```markdown
  | Before                  | After                 |
  | ----------------------- | --------------------- |
  | ![Before](./before.png) | ![After](./after.png) |
  ```

  On the `gh --attach` path, write the local path as shown and gh rewrites
  it. On the gh-imgup path, paste the URL the CLI printed instead.

- **Stack wide images:** Put a bold **Before** caption above the first image and
  **After** above the second. Stacking prevents unreadable shrinkage.
- **Repeat by theme:** Use one block per theme. Name the theme in each caption,
  such as "Before (dark)" and "After (dark)."

## §examples

These examples apply the capture and upload rules to common changes.

### A CSS Spacing Bug Fix (Before/After Pair)

A list's rows are cramped because their vertical padding is too small.

1. Run the buggy list before editing. If already fixed, follow step 2 in
   `SKILL.md`. For a PR targeting a release or stacked branch, use the
   merge-base commit shared by that branch and the PR head. The branch tip
   may include unrelated changes.
2. Open the list with seeded fixture rows at a fixed viewport.
3. Capture only the list as `before.png`.
4. Apply the padding fix if needed. Reload the same route, viewport, and
   fixture data with the fix.
5. Capture the same element and framing as `after.png`.
6. Confirm the width matches. The height should grow by the added padding.
7. If both themes apply, repeat as `before-dark.png` and `after-dark.png`.
8. Apply the full review under Compose and Attach to every image.
9. Upload by the Compose and Attach decision order. Put a labeled pair for
   each palette in the PR description.

### A Net-New Component (Single _after_ Shot)

A new empty-state card has no meaningful before state.

1. Open the empty state with fixture data at a fixed viewport.
2. Capture the card with a little padding as `after.png`.
3. Add a dark variant when relevant.
4. Apply the full review under Compose and Attach.
5. Upload by the Compose and Attach decision order.
6. Put one shot captioned "Empty state" in the PR description.
