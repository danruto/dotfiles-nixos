local typescript_filetypes = {
	"javascript",
	"javascriptreact",
	"javascript.jsx",
	"typescript",
	"typescriptreact",
	"typescript.tsx",
}

local function local_typescript(bufnr)
	for dir in vim.fs.parents(vim.api.nvim_buf_get_name(bufnr)) do
		local tsc = vim.fs.joinpath(dir, "node_modules", ".bin", "tsc")
		local tsserver = vim.fs.joinpath(dir, "node_modules", "typescript", "lib", "tsserver.js")
		if vim.fn.executable(tsc) == 1 or vim.fn.filereadable(tsserver) == 1 then
			return dir, tsc, tsserver
		end
	end
end

local function typescript_root(bufnr, fallback)
	return vim.fs.root(bufnr, { "tsconfig.json", "jsconfig.json", "package.json", ".git" }) or fallback
end

return {
	{
		"neovim/nvim-lspconfig",
		config = function()
			vim.api.nvim_create_autocmd("FileType", {
				group = vim.api.nvim_create_augroup("NativeTypeScriptLsp", { clear = true }),
				pattern = typescript_filetypes,
				callback = function(event)
					local install_root, tsc, tsserver = local_typescript(event.buf)
					if install_root and vim.fn.executable(tsc) == 1 and vim.fn.filereadable(tsserver) == 0 then
						vim.lsp.start({
							name = "typescript-native",
							cmd = { tsc, "--lsp", "--stdio" },
							root_dir = typescript_root(event.buf, install_root),
						}, { bufnr = event.buf })
					end
				end,
			})

			vim.diagnostic.config({
				virtual_text = {
					enabled = true,
					prefix = function(diagnostic)
						if diagnostic.severity == vim.diagnostic.severity.ERROR then
							return "🭰× "
						elseif diagnostic.severity == vim.diagnostic.severity.WARN then
							return "🭰▲ "
						else
							return "🭰• "
						end
					end,
					suffix = "🭵",
				},
				underline = true,
				signs = {
					text = {
						[vim.diagnostic.severity.ERROR] = " ×",
						[vim.diagnostic.severity.WARN] = " ▲",
						[vim.diagnostic.severity.HINT] = " •",
						[vim.diagnostic.severity.INFO] = " •",
					},
				},
			})

			vim.filetype.add({
				extension = {
					env = "env",
				},
				filename = {
					[".env"] = "env",
				},
				pattern = {
					["%.env%.[%w_.-]+"] = "env",
				},
			})

			-- Not required with lazy-lsp preferred servers
			local servers = {
				-- "basedpyright",
				"bashls",
				"biome",
				"dartls",
				"dockerls",
				"fish_lsp",
				"gh_actions_ls",
				"golangci_lint_ls",
				-- "gopls",
				"graphql",
				"html",
				"jsonls",
				"lua_ls",
				-- "nil_ls",
				-- "ruff",
				-- "rust_analyzer",
				-- "roslyn_ls", -- Use version from roslyn.nvim instead
				"tailwindcss",
				-- "ts_ls", -- Use the version from typescript-tools instead
				"ty",
				-- "zls",
			}

			local tailwind_root_dir = vim.lsp.config.tailwindcss.root_dir
			vim.lsp.config.tailwindcss = {
				root_dir = function(bufnr, on_dir)
					if vim.fn.executable("tailwindcss-language-server") == 1 then
						return tailwind_root_dir(bufnr, on_dir)
					end
					for dir in vim.fs.parents(vim.api.nvim_buf_get_name(bufnr)) do
						local server = vim.fs.joinpath(dir, "node_modules", ".bin", "tailwindcss-language-server")
						if vim.fn.executable(server) == 1 then
							return tailwind_root_dir(bufnr, on_dir)
						end
					end
				end,
			}

			vim.lsp.enable(servers)

			vim.lsp.config.lua_ls = {
				settings = {
					Lua = {
						workspace = {
							ignoreSubmodules = true,
							library = { vim.env.VIMRUNTIME },
						},
					},
				},
			}

			vim.lsp.config.nil_ls = {
				settings = {
					["nil"] = {
						nix = {
							autoArchive = true,
						},
					},
				},
			}
		end,
	},
	{
		"dundalek/lazy-lsp.nvim",
		event = "InsertEnter",
		dependencies = {
			"neovim/nvim-lspconfig",
		},
		opts = {
			use_vim_lsp_config = true,
			excluded_servers = {
				"sqls",
				"denols",
				"flow",
				"nixd",
				"tsserver",
				"rust_analyzer",
				"bazelrc-lsp",
				"ruff_lsp",
				"bufls",
				"typst_lsp",
				"omnisharp",
				"csharp_ls",
			},
			preferred_servers = {
				python = { "basedpyright", "ruff" },
				-- rust = { "rust_analyzer" },
				rust = {},
				-- nix = { "nil" },
				javascript = { "tsserver" },
				javascriptreact = {},
				["javascript.tsx"] = {},
				typescript = { "biome", "eslint" },
				typescriptreact = { "biome", "eslint" },
				["typescript.tsx"] = {},
				-- typescript = { "typescript-tools" },
				-- ["typescript.tsx"] = { "typescript-tools" },
				-- typescriptreact = { "typescript-tools" },
				go = { "gopls" },
				yaml = { "yamlls" },
				zig = { "zls" },
			},
			prefer_local = true,
		},
	},
	{
		"saecki/crates.nvim",
		event = { "BufRead Cargo.toml" },
		opts = {
			completion = {
				cmp = { enabled = false },
			},
		},
	},
	{
		"stevearc/conform.nvim",
		event = "BufWritePre",
		cmd = "ConformInfo",
		keys = {
			{
				"<leader>cF",
				function()
					require("conform").format({ async = true, lsp_fallback = true, formatters = { "injected" } })
				end,
				mode = { "n", "v" },
				desc = "Format Injected Langs",
			},
		},
		opts = function()
			local js_formatters = { "biome-check", "prettierd", "prettier", "eslint_d", stop_after_first = true }
			return {
				formatters_by_ft = {
					lua = { "stylua" },
					json = { "fixjson" },
					python = { "isort", "black" },
					nix = { "nixpkgs_fmt" },
					javascript = js_formatters,
					typescript = js_formatters,
					javascriptreact = js_formatters,
					typescriptreact = js_formatters,
				},
				-- Set up format-on-save
				format_on_save = { timeout_ms = 500, lsp_fallback = true },
				formatters = {
					stylua = {},
				},
			}
		end,
	},
	{
		"pmizio/typescript-tools.nvim",
		-- event = "LspAttach",
		ft = { "typescript", "typescriptreact", "typescript.tsx" },
		dependencies = { "nvim-lua/plenary.nvim", "neovim/nvim-lspconfig" },
		opts = {
			root_dir = function(bufnr, on_dir)
				local install_root, _, tsserver = local_typescript(bufnr)
				if install_root and vim.fn.filereadable(tsserver) == 1 then
					on_dir(typescript_root(bufnr, install_root))
				end
			end,
			-- CodeLens
			-- WARNING: Experimental feature also in VSCode, because it might hit performance of server.
			-- possible values: ("off"|"all"|"implementations_only"|"references_only")
			code_lens = "all",
		},
	},
	{
		"mrcjkb/rustaceanvim",
		dependencies = { "neovim/nvim-lspconfig" },
		version = "^6", -- Recommended
		lazy = false,
		ft = { "rust" },
	},
	{
		"seblyng/roslyn.nvim",
		---@module 'roslyn.config'
		---@type RoslynNvimConfig
		ft = { "cs" },
		opts = {
			-- your configuration comes here; leave empty for default settings
		},
	},
	{
		"olexsmir/gopher.nvim",
		ft = "go",
		build = function()
			vim.cmd.GoInstallDeps()
		end,
		opts = {},
	},
	{
		"saghen/blink.cmp",
		-- name = "blink-cmp",
		lazy = false, -- lazy loading handled internally
		-- optional: provides snippets for the snippet source
		dependencies = {
			"rafamadriz/friendly-snippets",
		},

		-- use a release tag to download pre-built binaries
		version = "*",

		-- OR build from source, requires nightly: https://rust-lang.github.io/rustup/concepts/channels.html#working-with-nightly-rust
		-- build = "cargo build --release",
		--
		keys = {
			{ "<Leader>a", vim.lsp.buf.code_action, desc = "Code actions" },
			{ "<Leader>rn", vim.lsp.buf.rename, desc = "Rename" },
			{ "K", vim.lsp.buf.hover, desc = "Hover" },
			{
				"<Leader>F",
				function()
					require("conform").format({ async = true, lsp_fallback = true })
				end,
				desc = "Format document",
			},
			{ "[d", vim.diagnostic.goto_prev, desc = "Go to prev diagnostic" },
			{ "]d", vim.diagnostic.goto_next, desc = "Go to next diagnostic" },
			{ "<Leader>?", vim.diagnostic.open_float, desc = "Line Diagnostics" },
		},

		opts = {
			appearance = {
				nerd_font_variant = "mono",
			},

			-- experimental auto-brackets support
			-- accept = { auto_brackets = { enabled = true } }
			signature = { enabled = true },

			keymap = {
				preset = "enter",
				["<Tab>"] = { "select_and_accept", "fallback" },
				["<S-Tab>"] = { "select_prev", "fallback" },
				-- ['<CR>'] = { 'select_and_accept' },
			},

			fuzzy = {
				prebuilt_binaries = {
					download = false,
				},
				implementation = "prefer_rust_with_warning",
			},

			completion = {
				ghost_text = {
					enabled = true,
				},
				documentation = {
					auto_show = true,
				},
				menu = {
					-- auto_show = function(ctx)
					-- 	return ctx.mode ~= "default"
					-- end,
					-- auto_show = false,
				},
			},

			sources = {
				default = { "lsp", "path", "snippets", "buffer" },
			},

			cmdline = {
				enabled = false,
			},
		},
		opts_extend = { "sources.default" },
	},
}
