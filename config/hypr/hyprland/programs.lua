return {
	-- kitty-single opens each window inside ONE shared kitty process (~5 MB/window)
	-- instead of a fresh process per window (~120 MB, mostly its own GL context).
	term = "kitty-single",
	browser = "zen-browser",
	torrent = "qbittorrent",
	fileManager = "kitty-single --class floating -e yazi",
	sysMonitor = "kitty-single --class floating -e btop",
	editor = "kitty-single --class floating -e nvim",
	music = "kitty-single --class floating -e ytm",
	menu = "fuzzel",
}
