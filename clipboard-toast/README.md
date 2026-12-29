# Clipboard Toast

A Noctalia plugin that shows a small two-line toast whenever the clipboard changes. It displays the copied text (trimmed to a configurable length) or a small image thumbnail. The toast is shown as a layer surface and does not create a notification history entry.

| Field | Value |
|---|---|
| Plugin ID | `boesi/clipboard-toast` |
| Version | 1.0.1 |
| Author | boesi |
| License | MIT |

## Entries

| Type | ID | Description |
|---|---|---|
| Service | `boesi/clipboard-toast:controller` | Watches clipboard changes and controls the toast. |
| Layer | `boesi/clipboard-toast:toast` | The toast layer surface shown on the focused output. |

## Usage

Enable the plugin in Noctalia (**Settings -> Plugins**). Once enabled, the service starts a `wl-paste --watch` process automatically and shows a toast on every clipboard change.

- **Text copy:** shows "Copied to clipboard" and a trimmed single-line preview of the copied text.
- **Image copy:** shows "Image copied" and a small thumbnail (when image preview is enabled).
- **Sensitive copy:** clipboard offers that include `x-kde-passwordManagerHint` (for example password managers, or `wl-copy --sensitive`) are masked by default.

No panel or launcher provider is included. The toast is click-through and hides automatically after the configured duration.

For manual testing via IPC:

```sh
noctalia msg plugin boesi/clipboard-toast:controller all show "Hello from clipboard toast"
noctalia msg plugin boesi/clipboard-toast:controller all hide
```

## Settings

| Setting | Type | Default | Description |
|---|---|---|---|
| Display duration (ms) | int | 3000 | How long the toast stays visible (500-15000 ms). |
| Max characters | int | 120 | Clipboard text is trimmed to this length (10-1000). |
| Show image preview | bool | true | Show an image preview when an image is copied. |
| Hide sensitive content | bool | true | Mask sensitive clipboard contents (for example from password managers). |

Notes:

- `Display duration` and `Max characters` apply on the next clipboard change.
- `Show image preview` and `Hide sensitive content` are read when the watcher starts, so changing them takes effect after disabling/enabling the plugin (or restarting Noctalia).

## Requirements

- `wl-clipboard` (provides `wl-paste`; required for clipboard watching).
- Recommended: `graphicsmagick` (`gm`) or `ffmpeg` to create a smaller image preview file. Without either tool, the original image is used and scaled by the UI.

## Development

Run the automated tests from the repository root:

```sh
./clipboard-toast/tests/run.sh
```

Validate the plugin manifest with Noctalia from the repository root:

```sh
noctalia plugins lint ./clipboard-toast
```

From inside the `clipboard-toast/` directory, use `./tests/run.sh` and `noctalia plugins lint .` instead.

The test suite checks `clipboard-line.sh` with stubbed tools as well as version consistency across `plugin.toml`, `README.md`, and (when present at the repository root) `catalog.toml`.

## Behavior and privacy

- Runs `wl-paste --watch` to receive clipboard changes. No network access.
- Reads clipboard content to build the preview. Text is normalized to a single line and trimmed.
- Sensitive clipboard offers (`x-kde-passwordManagerHint`) are not shown when "Hide sensitive content" is enabled.
- For image previews, a temporary PNG is written under `$XDG_RUNTIME_DIR/boesi-clipboard-toast/` with owner-only access. The active preview is removed when the toast hides; stale files are cleaned when the service starts or exits. The directory is limited to this plugin's preview files.
- No notification history entry is created.

## License

MIT
