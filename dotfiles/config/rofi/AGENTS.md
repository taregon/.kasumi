# Configuración de rofi

Fuente: `dotfiles/config/rofi/`, enlazado en `~/.config/rofi`.

## Estructura

- Entrada: `config.rasi` fija fuente, modos y el tema con `@theme`; los archivos
  de `themes/` importan el tema base y ajustan lo suyo
- Tema base: `kasumi-full.rasi` tiene la paleta y la caja de los widgets; las
  variantes no repiten colores, para que un cambio de paleta las alcance
- Sobrescritura: `-theme` carga un tema y `-theme-str` cambia propiedades
  sueltas; se aplican en el orden de la línea, así que el último gana
- Precedencia: `-theme-str` evita editar un tema compartido; preferirlo antes
  que duplicar un archivo para un solo menú

## Modo dmenu

- Entrada: lee un candidato por línea por stdin y devuelve por stdout la línea
  elegida, con salto final; recortar lo que se haya agregado solo para mostrar
- Libre: sin `-no-custom` se acepta un texto escrito que no está en la lista
- Salida: `-format` cambia lo que devuelve; `d` da el índice de la fila, de 1 a
  N, que distingue dos candidatos con idéntico texto sin comparar cadenas
- Prompts: `-p` titula el campo de escritura y `-mesg` es la línea de contexto
  que va debajo
- Orden: se muestra el orden de entrada; dejar primero lo que conviene elegir
  con Enter y marcar las demás filas solo de forma visual

## Marcado

- Pango: `-mesg` interpreta marcado; escapar `&`, `<` y `>` antes de pasarlo o
  el texto sale recortado
- Saltos: un salto de línea real en el texto del mensaje agrega una línea y sube
  la ventana en alto
- Ajuste: el mensaje corta por palabras y, cuando no cabe, crece en vez de
  recortar; para partir en un punto concreto, insertar el salto uno mismo
- Cupo: al calcular cuánto texto cabe en una línea, medirlo; el corte por
  palabras desperdicia el final de la línea y un conteo de caracteres engaña

## Geometría

- Ancho: `window { width: …; }` en píxeles o porcentaje; el texto largo no
  ensancha la ventana, se ajusta a lo pedido
- Alto: sale del contenido; `listview { lines: N; dynamic: true; }` limita las
  filas sin reservar las que faltan cuando hay menos candidatos
- Filas: `element { padding: … }` indenta el texto de cada fila y `listview`
  suma su propio relleno, así que las filas pueden quedar corridas respecto del
  prompt y del mensaje
- Alineación: para que prompt, mensaje y filas arranquen en la misma columna,
  mover el relleno horizontal de `listview` a `element`
- Widgets: el orden y la presencia salen de `mainbox { children: [ … ]; }`; un
  tema que no nombra `message` no muestra `-mesg` aunque se pase

## Verificación

- Lanzamiento: `pkill -x rofi` antes de cada prueba; una instancia anterior se
  queda en pantalla y contamina la medición
- Estabilidad: alimentar con una lista conocida por stdin y medir el alto de la
  ventana; cada línea extra del mensaje suma un alto fijo, así se sabe cuántas
  ocupa sin leer el texto
- Caja: medir con `grim` sobre la ventana con un `background-color` de
  depuración que no exista en el fondo, y quitar el override después
- Capturas: un modelo de visión sirve para leer texto, pero no para juzgar
  proporciones ni cortes de línea; confirmar con la medición de píxeles
