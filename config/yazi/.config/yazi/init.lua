-- Sharp outer borders
require("full-border"):setup {
    set = ui.Border.PLAIN,
}

-- Left header badge
Header:children_add(function()
    return ui.Line {
        ui.Span(" 記録 // FILES "):reverse():bold(),
        ui.Span(" "),
    }
end, 500, Header.LEFT)
