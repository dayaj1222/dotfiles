-- greetd starts Hyprland without the login shell's PATH, so ~/.local/bin
-- (kitty-single, ytm, ...) is missing and the keybinds that use it fail.
do
	local local_bin = os.getenv("HOME") .. "/.local/bin"
	local path = os.getenv("PATH") or "/usr/bin"
	if path:sub(1, #local_bin + 1) ~= local_bin .. ":" then
		hl.env("PATH", local_bin .. ":" .. path)
	end
end
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("XCURSOR_THEME", "Bibata-Material-Cloud")
hl.env("XCURSOR_SIZE", "26")
hl.env("HYPRCURSOR_THEME", "Bibata-Material-Cloud")
hl.env("HYPRCURSOR_SIZE", "26")
