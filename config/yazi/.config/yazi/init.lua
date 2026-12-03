-- Sharp outer borders
require("full-border"):setup {
	set = ui.Border.PLAIN,
}

-- Clean header label without background box
Header:children_add(function()
	return ui.Line {
		ui.Span(" FS-01 // 記録 // FILES "):fg("#ffffff"):bold(),
		ui.Span(" "),
	}
end, 500, Header.LEFT)
