-- Suppress maximize requests
hl.window_rule({
	name = "suppress-maximize-events",
	match = { class = ".*" },
	suppress_event = "maximize",
})

-- Fix XWayland dragging
hl.window_rule({
	name = "fix-xwayland-drags",
	match = {
		class = "^$",
		title = "^$",
		xwayland = true,
		float = true,
		fullscreen = false,
		pin = false,
	},
	no_focus = true,
})

-- Spotify
hl.window_rule({
	name = "spotify-float",
	match = { class = "Spotify" },
	float = true,
	size = "1050 650",
	center = true,
	border_size = 3,
})

-- Thunar
hl.window_rule({
	name = "Thunar",
	match = { class = "thunar" },
	float = true,
	size = "1000 700",
	center = true,
	border_size = 2,
})

-- MPV
hl.window_rule({
	name = "mpv",
	match = { class = "mpv" },
	float = true,
	size = "1000 700",
	border_size = 2,
	center = true,
})

-- Swappy
hl.window_rule({
	name = "swappy-float",
	match = { class = "swappy" },
	float = true,
	border_size = 2,
	center = true,
})

-- imv
hl.window_rule({
	name = "imv-float",
	match = { class = "imv" },
	float = true,
	border_size = 2,
	center = true,
})

-- Veracrypt
hl.window_rule({
	name = "veracrypt-float",
	match = { class = "veracrypt" },
	float = true,
	border_size = 3,
})

-- Python GUI
hl.window_rule({
	name = "python3-float",
	match = { class = "python3" },
	float = true,
	border_size = 3,
})
-- Pavucontrol
hl.window_rule({
	name = "Pavucontrol",
	match = { class = "org.pulseaudio.pavucontrol" },
	float = true,
	size = "800 600",
	border_size = 2,
	center = true,
})

-- Generic floating class or window title
hl.window_rule({
	name = "floating-class",
	match = {
		class = "floating",
	},
	float = true,
	size = "1000 700",
	border_size = 2,
	center = true,
})
-- Floating for pygame
hl.window_rule({
	name = "pygame",
	match = {
		class = "pygame",
	},
	float = true,
	border_size = 2,
	center = true,
})

-- pi-vision-panel sets its own size from the capture's aspect ratio and is
-- frameless, so it must not be tiled, decorated, or animated.
hl.window_rule({
	name = "pi-vision-panel",
	match = { class = "pi-vision-panel" },
	float = true,
	center = true,
	no_anim = true,
})

-- nmtui
hl.window_rule({
	name = "nmtui-float",
	match = { title = "nmtui" },
	float = true,
	workspace = "99",
	center = true,
})

-- MComix
hl.window_rule({
	name = "MComix",
	match = { class = "MComix" },
	float = true,
	size = "1200 800",
	border_size = 2,
	center = true,
})

-- Transmission
hl.window_rule({
	name = "transmission-float",
	match = { class = ".*transmission.*" },
	float = true,
	size = "800 600",
	border_size = 2,
	center = true,
})

-- qBittorrent
hl.window_rule({
	name = "qbittorrent-float",
	match = { class = ".*qbittorrent.*" },
	float = true,
	size = "1100 700",
	border_size = 2,
	center = true,
})

-- Zathura Window Rule (Hyprland Lua API)
hl.window_rule({
	name = "zathura_floating",
	match = { class = "org.pwmt.zathura" },
	float = true,
	size = "1200 800",
	border_size = 2,
})

-- nwg-look
hl.window_rule({
	name = "nwg-look",
	match = { class = "nwg-look" },
	float = true,
	size = "800 600",
	center = true,
})

-- Kvantum manager
hl.window_rule({
	name = "Kvantummanager",
	match = { class = "kvantummanager" },
	float = true,
	size = "800 600",
	center = true,
})

-- xdg-desktop-portal-gtk
hl.window_rule({
	name = "xdg-desktop-portal-gtk",
	match = { class = "xdg-desktop-portal-gtk" },
	float = true,
	size = "1000 600",
	center = true,
})
hl.window_rule({
	name = "zen-library-float",
	match = {
		class = "zen",
		title = "^Library$",
	},
	float = true,
	size = "1000 700",
	center = true,
	border_size = 2,
})

-- Little Zen: Zen's small popup window for links from other apps and quick
-- lookups. Its title is "Little Zen" or "<page> — Little Zen".
hl.window_rule({
	name = "zen-little-window",
	match = {
		class = "^zen$",
		initial_title = ".*Little Zen$",
	},
	float = true,
	center = true,
	border_size = 2,
})

-- Packet Tracer sub-windows (device properties, dialogs)
hl.window_rule({
	name = "packettracer-subwindows-float",
	match = {
		class = "PacketTracer",
		title = "^PC",
	},
	float = true,
	size = "950 700",
	center = true,
	border_size = 2,
})

-- Lutris
hl.window_rule({
	name = "lutris",
	match = {
		class = "net.lutris.Lutris",
	},
	float = true,
	size = "1000 700",
	center = true,
	border_size = 2,
})

-- R Graphics plot windows
hl.window_rule({
	name = "r-graphics-float",
	match = { class = "R_x11" },
	float = true,
	center = true,
	border_size = 2,
})

-- Noctalia
hl.layer_rule({
	name = "noctalia",
	match = {
		namespace = "^noctalia-(bar-.+|notification|dock|panel)$",
	},
	ignore_alpha = 0.5,
	blur = true,
	blur_popups = true,
})

-- Companion: floating, pinned, unfocused, borderless. The app resizes itself
-- to the sprite so it never covers the screen.
hl.window_rule({
	name = "companion",
	match = { class = "companion" },
	float = true,
	pin = true,
	no_focus = true,
	border_size = 0,
	no_blur = true,
})

-- Companion motion is owned by the app itself, which steers via Hyprland IPC
-- (see src/hypr.rs). Keeping a Lua timer here as well would fight it.
-- ponytail: motion in the app so mood behaviour (chase/flee) can drive it.
