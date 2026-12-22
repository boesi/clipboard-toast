--!nonstrict
-- Toast look: line 1 bold, line 2 smaller, icon or image preview.
local function render()
    local text = noctalia.state.get("clipboard_text") or ""
    local preview = noctalia.state.get("clipboard_preview") or ""

    local leading
    if preview ~= "" then
        leading = ui.image({
            path = preview,
            width = 104,
            height = 72,
            radius = 8,
            fit = "contain",
            border = "outline_variant",
            borderWidth = 1,
        })
    else
        leading = ui.glyph({ name = "clipboard", size = 22, color = "primary" })
    end

    layer.render(
        ui.row({
            gap = 12,
            padding = 16,
            fill = "surface_container/0.96",
            radius = 12,
            border = "outline_variant",
            borderWidth = 1,
            align = "center",
        }, {
            leading,
            ui.column({ gap = 4 }, {
                ui.label({
                    text = preview ~= "" and noctalia.tr("toast.image_title") or noctalia.tr("toast.copied_title"),
                    fontSize = 14,
                    fontWeight = "bold",
                    color = "on_surface",
                }),
                ui.label({
                    text = preview ~= "" and noctalia.tr("toast.preview_hint") or text,
                    fontSize = 11,
                    color = "on_surface/0.75",
                    maxWidth = 440,
                    maxLines = 1,
                }),
            }),
        })
    )
end

noctalia.state.watch("clipboard_text", render)
noctalia.state.watch("clipboard_preview", render)
render()
