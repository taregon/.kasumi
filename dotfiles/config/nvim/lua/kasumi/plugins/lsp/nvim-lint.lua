-- ██╗     ██╗███╗   ██╗████████╗███████╗██████╗
-- ██║     ██║████╗  ██║╚══██╔══╝██╔════╝██╔══██╗
-- ██║     ██║██╔██╗ ██║   ██║   █████╗  ██████╔╝
-- ██║     ██║██║╚██╗██║   ██║   ██╔══╝  ██╔══██╗
-- ███████╗██║██║ ╚████║   ██║   ███████╗██║  ██║
-- ╚══════╝╚═╝╚═╝  ╚═══╝   ╚═╝   ╚══════╝╚═╝  ╚═╝
--
-- Este plugin proporciona una interfaz para mostrar y manejar
-- los errores y advertencias producidos por los linters,
--  https://github.com/mfussenegger/nvim-lint?tab=readme-ov-file#available-linters
-- NOTA: no incluye los linters en sí mismos.
-- Los linters que puedes utilizar son los que dispone :Mason
-- Si ocupas uno, recuerda agregar su instalación en: mason-tool-installer
-- WARN:  Para ver los mensajes de diagnostico, debes agregar las extensiones en nvim-lspconfig.lua
--
local lint = require("lint")

lint.linters_by_ft = {
   	-- Deshabilitado shellcheck independiente porque bashls
	-- ya integra linting con shellcheck, lo que causaba mensajes
	-- virtuales duplicados para el mismo diagnóstico.
	-- sh       = { "shellcheck" },

	-- stylua: ignore start
	json     = { "jsonlint" },
	json5    = { "deno" },
	jsonc    = { "deno" },
	lua      = { "luacheck" }, -- Debes tener instalado: luarocks
	markdown = { "markdownlint" },
    -- python = { "pylint" }, -- Podría usarse ruff, pero provoca diagnósticos duplicados
	sql      = { "sqlfluff" },
	yaml     = { "yamllint" },
	-- stylua: ignore end
}

-- Suprime los warnings al agregar el valor como global
lint.linters.luacheck.args = {
	"--globals",
	"vim",
}

lint.linters.yamllint.args = {
	"-f",
	"parsable",
	"-c",
	vim.fn.expand("~/.config/nvim/lua/kasumi/goodies/yamllint.yaml"),
	"-",
}

-- markdownlint viene del sistema (markdownlint-cli) y no de Mason, para tener
-- una sola versión en CLI y nvim; desactiva MD013 (líneas demasiado largas).
lint.linters.markdownlint.args = {
	"--stdin",
	"--disable",
	"MD013",
}
-- PEND: Faltan realizar pruebas o descartar esta idea
-- https://docs.sqlfluff.com/en/stable/reference/cli.html
-- https://docs.sqlfluff.com/en/stable/rules.html#rule-aliasing.table
--
local sqlfluff = require("lint").linters.sqlfluff
sqlfluff.args = {
	-- "lint",
	-- "--format=json",
	-- "-–dialect=postgres",
	-- "--exclude-rules=LT01",
	-- "-",
}
