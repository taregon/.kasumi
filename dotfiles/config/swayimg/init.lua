-- ╒═════════════════════════════════════════════════════════╕
-- │      SWAYIMG · CONFIGURACIÓN (MIGRACIÓN DESDE IMV)      │
-- ╘═════════════════════════════════════════════════════════╛
-- Referencia completa: /usr/share/doc/swayimg/CONFIG.md
-- Ejemplo con todos los valores por defecto: /usr/share/swayimg/example.lua

-- ──「 GENERAL 」────────────────────────────────────────────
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
swayimg.decoration = false

-- ──「 LISTA DE IMÁGENES 」──────────────────────────────────
-- adjacent = true reproduce el comportamiento de imv-dir: al abrir un fichero
-- suelto desde el gestor de archivos se carga también el resto del directorio.
swayimg.imagelist.adjacent = true
swayimg.imagelist.order = "mtime"
swayimg.imagelist.fsmon = true

-- ──「 CAPA DE TEXTO 」──────────────────────────────────────
-- Se alterna con `t`.
swayimg.text.font = "JetBrainsMono Nerd Font"
swayimg.text.size = 20
swayimg.text.padding = 16
swayimg.text.color = 0xF0CADBE0
swayimg.text.shadow = 0xF5637377
swayimg.text.background = 0x9922272B -- fondo semitransparente, legible
swayimg.text.timeout = 4 -- ocultar sola a los 4s
swayimg.text.status_timeout = 2

-- ──「 VISOR 」──────────────────────────────────────────────
swayimg.viewer.default_scale = "optimal"
swayimg.viewer.default_position = "center"
swayimg.viewer.loop = true
swayimg.viewer.preload = 2
swayimg.viewer.history = 10
swayimg.viewer.drag_button = "MouseLeft"

swayimg.viewer.set_window_background(0xFF171C20)
swayimg.viewer.set_image_chessboard(16, 0xff2b2b31, 0xff3a3a42)

-- ──「 PRESENTACIÓN / SLIDESHOW 」───────────────────────────
swayimg.slideshow.timeout = 4
swayimg.slideshow.default_scale = "height"
swayimg.slideshow.loop = true
swayimg.slideshow.text = { topleft = { "{name}" } }
swayimg.slideshow.set_window_background("auto")

-- ──「 GALERÍA / RETURN DESDE EL VISOR 」────────────────────
swayimg.gallery.thumb_size = 200
swayimg.gallery.padding_size = 8
swayimg.gallery.border_size = 6
swayimg.gallery.border_color = 0xff89b4fa
swayimg.gallery.selected_color = 0xEBFFCF94
swayimg.gallery.unselected_color = 0xff1e1e2e
swayimg.gallery.window_color = 0xff11111b
swayimg.gallery.hover = true

-- ──「 CACHÉ DE MINIATURAS 」────────────────────────────────
-- Caché persistente de miniaturas: la segunda vez que abres una carpeta
-- grande es mucho más rápida.
swayimg.gallery.pstore = true
-- swayimg NO expande `~`: con esa forma crea un directorio literal `~/.cache/…`
-- dentro del directorio desde el que se lanza (y las miniaturas acaban
-- repartidas por cada carpeta que visitas). Se resuelve la ruta aquí.
local cache_home = os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")
swayimg.gallery.pstore_path = cache_home .. "/swayimg/thumbnails.db"
swayimg.gallery.embedded_thumb = true
-- Con miniaturas pequeñas caben muchas por pantalla, así que una caché de 200
-- se llena y al retroceder se regeneran; 600 cubre varias pantallas.
swayimg.gallery.cache = 600
-- Genera por adelantado las miniaturas que aún no se ven: suaviza el
-- desplazamiento a cambio de trabajo en segundo plano.
swayimg.gallery.preload = true

-- ──「 ESQUEMA DE TEXTO 」───────────────────────────────────
-- (5.6+) Esquema del overlay por modo: mapa posición → lista de plantillas.
if swayimg.viewer.text then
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
end

-- ──「 UTILIDADES 」─────────────────────────────────────────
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

-- Cita para la shell, que es quien recibe el mandato de os.execute.
local function shell_quote(s)
	return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- Cita para lf, que analiza el mandato por su cuenta: el escapado POSIX de
-- comillas simples no existe para él ('a'\''b' se parte en dos órdenes), pero sí
-- las comillas dobles con \\ y \" escapados. Sin comillas, un espacio o un
-- punto y coma parten la orden y la marca no llega a su destino.
local function lf_quote(s)
	return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
end

-- lf lee el protocolo remoto por líneas: un salto de línea cortaría la orden.
-- Además `lf -remote` devuelve 0 aunque no haya servidor (medido: con lf cerrado
-- solo escribe el fallo en la salida de error), así que el éxito se decide por
-- la salida: vacía si el servidor aceptó el mandato.
local function lf_remote(command)
	if command:find("[\r\n]") then
		return false, "salto de línea en la orden"
	end
	local pipe = io.popen("lf -remote " .. shell_quote(command) .. " 2>&1")
	if not pipe then
		return false, "no se pudo ejecutar lf"
	end
	local out = pipe:read("a") or ""
	pipe:close()
	if out == "" then
		return true
	end
	if out:find("connection refused") or out:find("no such file or directory") then
		return false, "lf no está abierto"
	end
	return false, (out:gsub("%s+$", ""):match("([^\n]*)$") or "lf no responde")
end

-- lf no puede marcar una ruta con espacios ni tabuladores: `toggle` la parte en
-- dos fichas fantasma aunque vaya entre comillas simples, dobles o con barra
-- invertida (medido con lf r42). Mejor avisar que dejar la selección con rutas
-- que no existen.
local function lf_mark(path)
	if path:find("[\r\n]") then
		return false, "lf no admite saltos de línea en la ruta"
	end
	if path:find("%s") then
		return false, "lf no admite espacios en la ruta"
	end
	return lf_remote("send toggle " .. lf_quote(path))
end

-- ──「 ATAJOS 」─────────────────────────────────────────────
-- Zoom: los atajos nativos están en las teclas `equal` y `minus`, y en esta
-- distribución la tecla produce el keysym `plus`, que swayimg no enlaza y
-- anuncia como «Unhandled key: plus». Se enlazan aquí, con el mismo paso del
-- 10 % que usa la documentación, junto con los del teclado numérico.
local function zoom(factor)
	swayimg.viewer.scale = swayimg.viewer.scale * factor
end

for _, key in ipairs({ "plus", "KP_Add" }) do
	swayimg.viewer.on_key(key, function()
		zoom(1.1)
	end)
end
for _, key in ipairs({ "KP_Subtract" }) do
	swayimg.viewer.on_key(key, function()
		zoom(1 / 1.1)
	end)
end

-- Galería: el nativo está en `equal` y `minus` (10 px por pulsación), así que
-- aquí van `plus` y el teclado numérico, con el mismo paso. Backspace no existe
-- en la galería (reinicia escala del visor), así que se usa para devolver el
-- tamaño por defecto.
local thumb_step = 10
local thumb_min = 40
for _, key in ipairs({ "plus", "KP_Add" }) do
	swayimg.gallery.on_key(key, function()
		swayimg.gallery.thumb_size = swayimg.gallery.thumb_size + thumb_step
	end)
end
for _, key in ipairs({ "KP_Subtract" }) do
	swayimg.gallery.on_key(key, function()
		swayimg.gallery.thumb_size = math.max(swayimg.gallery.thumb_size - thumb_step, thumb_min)
	end)
end
swayimg.gallery.on_key("backspace", function()
	swayimg.gallery.thumb_size = 200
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

-- e: abrir la imagen en GIMP
swayimg.viewer.on_key("e", function()
	local img = swayimg.viewer.get_image()
	if img then
		os.execute(string.format("gimp %q &", img.path))
	end
end)

-- ──「 ATAJOS COMUNES 」─────────────────────────────────────
-- Los tres modos exponen `on_key` y `get_image` con la misma firma, así que los
-- atajos se registran una sola vez por modo en vez de copiarlos.
-- Delete no se reasigna: ya es el atajo nativo para sacar la imagen de la lista,
-- y el nativo además pasa a la siguiente.
local function bind_common(ctx)
	-- "q" sale (imv usaba q; swayimg usa Esc)
	ctx.on_key("q", function()
		swayimg.exit()
	end)

	-- Shift+Delete: a la papelera de verdad (trash-cli / gio, reversible)
	ctx.on_key("Shift+Delete", function()
		local img = ctx.get_image()
		if img and trash_file(img.path) then
			swayimg.imagelist.remove(img.path)
			-- lf no puede desmarcar un fichero que ya no existe, así que deja la
			-- ruta fantasma en su selección. Ni `reload` ni `renew` la recortan
			-- (medido); solo lo hacen un `cd` a la misma carpeta, un `unselect`
			-- o el temporizador de `set period`. No se toca desde aquí.
			swayimg.text.status = "A la papelera: " .. basename(img.path)
		end
	end)

	-- y: copiar la ruta al portapapeles
	ctx.on_key("y", function()
		local img = ctx.get_image()
		if img then
			os.execute(string.format("printf '%%s' %q | wl-copy", img.path))
			swayimg.text.status = "Copiada: " .. img.path
		end
	end)
end

bind_common(swayimg.viewer)
bind_common(swayimg.slideshow)
bind_common(swayimg.gallery)

-- ──「 MARCAR EN LF 」───────────────────────────────────────
-- Insert conserva el icono de marca nativo y además marca el fichero en lf, de
-- modo que los atajos de lf ya configurados (d, y, p, D…) trabajan sobre la
-- selección. No se envía nada más: vaciar la selección es cosa de lf (`u`).
-- El mandato va sin `$id`, así que se difunde a todos los clientes de lf.
local function bind_marks(ctx)
	ctx.on_key("Insert", function()
		local img = ctx.get_image()
		if not img then
			return
		end
		ctx.mark_image()
		local ok, why = lf_mark(img.path)
		if ok then
			swayimg.text.status = "lf: " .. basename(img.path)
		else
			swayimg.text.status = "Marcada solo aquí: " .. why
		end
	end)
end

bind_marks(swayimg.viewer)
bind_marks(swayimg.slideshow)
bind_marks(swayimg.gallery)

-- ──「 DESPLAZAMIENTO 」─────────────────────────────────────
-- Scroll: sin Ctrl mueve la imagen (por defecto), con Ctrl hace zoom sobre el
-- puntero. (5.7+) `on_scroll` sustituye al manejador nativo, así que aquí se
-- reimplementan ambos casos.
if swayimg.viewer.on_scroll then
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
end
