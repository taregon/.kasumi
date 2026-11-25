-- ╒══════════════════════════════════════════════════════════╕
-- │  swayimg · configuración (migración desde imv)           │
-- ╘══════════════════════════════════════════════════════════╛
-- Referencia completa: /usr/share/doc/swayimg/CONFIG.md
-- Ejemplo con todos los valores por defecto: /usr/share/swayimg/example.lua

--------------------------------------------------------------------------------
-- General
--------------------------------------------------------------------------------
-- La API de swayimg llega como global en el entorno del fichero. Se liga a un
-- local para que el servidor de lenguaje no marque como indefinida cada uno de
-- sus usos (y siga avisando de una errata en el nombre); de ahí la única
-- supresión, en la línea que lee el global.
---@diagnostic disable-next-line: undefined-global
local swayimg = swayimg

swayimg.mode = "viewer"
swayimg.antialiasing = true
swayimg.exif_orientation = true

-- En Sway el modo overlay viene activado por defecto: abre una ventana flotante
-- del tamaño de la ventana que tenga el foco. Para comportarse como imv
-- (ventana propia, regla de Sway con 70%) lo desactivamos.
swayimg.overlay = false
swayimg.decoration = true

--------------------------------------------------------------------------------
-- Lista de imágenes
--------------------------------------------------------------------------------
-- adjacent = true reproduce el comportamiento de imv-dir: al abrir un fichero
-- suelto desde el gestor de archivos se carga también el resto del directorio.
swayimg.imagelist.adjacent = true
swayimg.imagelist.order = "numeric"
swayimg.imagelist.fsmon = true

--------------------------------------------------------------------------------
-- Capa de texto (se muestra/oculta con "t")
--------------------------------------------------------------------------------
swayimg.text.font = "JetBrainsMono Nerd Font"
swayimg.text.size = 20
swayimg.text.padding = 12
swayimg.text.color = 0xffd0d0d0
swayimg.text.background = 0xb3000000 -- fondo semitransparente, legible
swayimg.text.shadow = 0x80000000
swayimg.text.timeout = 4 -- ocultar sola a los 4s
swayimg.text.status_timeout = 2

swayimg.viewer.text = {
	topleft = {
		"{name}",
		"{format}\t{sizehr}",
		"{frame.width}x{frame.height}",
	},
	topright = {
		"{list.index} / {list.total}",
	},
}

--------------------------------------------------------------------------------
-- Visor
--------------------------------------------------------------------------------
swayimg.viewer.default_scale = "optimal"
swayimg.viewer.default_position = "center"
swayimg.viewer.loop = true
swayimg.viewer.preload = 1
swayimg.viewer.history = 1
swayimg.viewer.drag_button = "MouseLeft"

swayimg.viewer.set_window_background(0xff101014)
swayimg.viewer.set_image_chessboard(16, 0xff2b2b31, 0xff3a3a42)

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------
-- Envía un fichero a la papelera (freedesktop, la misma que usa Nautilus).
-- realpath guarda la ruta canónica en el .trashinfo: necesario porque
-- ~/.config/swayimg es un symlink a los dotfiles y, sin canonicalizar,
-- "trash-restore" no encuentra el fichero desde el directorio real.
-- trash-put (trash-cli) se usa como primera opción: gio trash falla con
-- ficheros de otro punto de montaje (USB, /tmp).
local function trash_file(path)
	local ok = os.execute(
		string.format(
			'f=$(realpath -- %q 2>/dev/null) && { trash-put -- "$f" 2>/dev/null || gio trash -- "$f"; }',
			path
		)
	)
	return ok == true or ok == 0
end

local function basename(path)
	return (path:match("([^/]+)$"))
end

--------------------------------------------------------------------------------
-- Atajos heredados de imv / añadidos
--------------------------------------------------------------------------------
-- "q" sale (imv usaba q; swayimg usa Esc)
swayimg.viewer.on_key("q", function()
	swayimg.exit()
end)

-- Espacio / Shift+Espacio: siguiente y anterior imagen
swayimg.viewer.on_key("space", function()
	swayimg.viewer.open("next")
end)
swayimg.viewer.on_key("Shift+space", function()
	swayimg.viewer.open("prev")
end)

-- Primera / última imagen
swayimg.viewer.on_key("Home", function()
	swayimg.viewer.open("first")
end)
swayimg.viewer.on_key("End", function()
	swayimg.viewer.open("last")
end)

-- Delete: solo saca la imagen de la lista (no toca el fichero)
swayimg.viewer.on_key("Delete", function()
	local img = swayimg.viewer.get_image()
	if img then
		swayimg.imagelist.remove(img.path)
	end
end)

-- Shift+Delete: a la papelera de verdad (trash-cli / gio, reversible)
swayimg.viewer.on_key("Shift+Delete", function()
	local img = swayimg.viewer.get_image()
	if img and trash_file(img.path) then
		swayimg.imagelist.remove(img.path)
		swayimg.text.status = "A la papelera: " .. basename(img.path)
	end
end)

-- y: copiar la ruta al portapapeles
swayimg.viewer.on_key("y", function()
	local img = swayimg.viewer.get_image()
	if img then
		os.execute(string.format("printf '%%s' %q | wl-copy", img.path))
		swayimg.text.status = "Copiada: " .. img.path
	end
end)

-- e: abrir la imagen en GIMP
swayimg.viewer.on_key("e", function()
	local img = swayimg.viewer.get_image()
	if img then
		os.execute(string.format("gimp %q &", img.path))
	end
end)

-- Scroll sin Ctrl: sigue moviendo la imagen (por defecto), con Ctrl: zoom
swayimg.viewer.on_scroll(function(kmods, horizontal, vertical)
	if kmods == "Ctrl" then
		if vertical then
			local mouse = swayimg.get_mouse_pos()
			local scale = swayimg.viewer.scale
			swayimg.viewer.set_abs_scale(scale - scale * vertical / 10.0, mouse.x, mouse.y)
		end
	else
		local pos = swayimg.viewer.get_position()
		swayimg.viewer.set_abs_position(pos.x + math.floor(horizontal * 50), pos.y + math.floor(vertical * 50))
	end
end)

--------------------------------------------------------------------------------
-- Presentación (slideshow)
--------------------------------------------------------------------------------
swayimg.slideshow.timeout = 5
swayimg.slideshow.default_scale = "fit"
swayimg.slideshow.loop = true
swayimg.slideshow.text = { topleft = { "{name}" } }
swayimg.slideshow.set_window_background("auto")

--------------------------------------------------------------------------------
-- Galería (Return desde el visor)
--------------------------------------------------------------------------------
swayimg.gallery.thumb_size = 200
swayimg.gallery.padding_size = 6
swayimg.gallery.border_size = 4
swayimg.gallery.border_color = 0xff89b4fa
swayimg.gallery.selected_color = 0xff313244
swayimg.gallery.unselected_color = 0xff1e1e2e
swayimg.gallery.window_color = 0xff11111b
swayimg.gallery.hover = true

-- Caché persistente de miniaturas: la segunda vez que abres una carpeta
-- grande es mucho más rápida.
swayimg.gallery.pstore = true
-- swayimg NO expande `~`: con esa forma crea un directorio literal `~/.cache/…`
-- dentro del directorio desde el que se lanza (y las miniaturas acaban
-- repartidas por cada carpeta que visitas). Se resuelve la ruta aquí.
local cache_home = os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")
swayimg.gallery.pstore_path = cache_home .. "/swayimg/thumbnails.db"
swayimg.gallery.embedded_thumb = true
swayimg.gallery.cache = 200

-- En galería: mismo Delete/Shift+Delete/y que en el visor
swayimg.gallery.on_key("Delete", function()
	local img = swayimg.gallery.get_image()
	if img then
		swayimg.imagelist.remove(img.path)
	end
end)
swayimg.gallery.on_key("Shift+Delete", function()
	local img = swayimg.gallery.get_image()
	if img and trash_file(img.path) then
		swayimg.imagelist.remove(img.path)
		swayimg.text.status = "A la papelera: " .. basename(img.path)
	end
end)
swayimg.gallery.on_key("y", function()
	local img = swayimg.gallery.get_image()
	if img then
		os.execute(string.format("printf '%%s' %q | wl-copy", img.path))
	end
end)
