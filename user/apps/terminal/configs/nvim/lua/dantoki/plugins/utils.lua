return {
	{
		"dmtrKovalenko/fff.nvim",
		dev = true,
		lazy = false,
		opts = {
			prompt_position = "top",
		},
		keys = {
			{
				"<Space>f",
				function()
					require("fff").find_files()
				end,
				desc = "Find Files (fff)",
			},
			{
				"<Space>/",
				function()
					require("fff").live_grep()
				end,
				desc = "Live Grep (fff)",
			},
		},
	},
	{
		"folke/snacks.nvim",
		priority = 1000,
		lazy = false,
		---@type snacks.Config
		opts = {
			-- your configuration comes here
			-- or leave it empty to use the default settings
			-- refer to the configuration section below
			animate = { enabled = false },
			bigfile = { enabled = true },
			bufdelete = { enabled = true },
			dashboard = {
				enabled = true,
				preset = {
					header = [[
██████╗ ██╗██╗  ██╗███████╗██╗         ██████╗ ██████╗ ██╗   ██╗███████╗██╗  ██╗
██╔══██╗██║╚██╗██╔╝██╔════╝██║         ██╔══██╗██╔══██╗██║   ██║██╔════╝██║  ██║
██████╔╝██║ ╚███╔╝ █████╗  ██║         ██████╔╝██████╔╝██║   ██║███████╗███████║
██╔═══╝ ██║ ██╔██╗ ██╔══╝  ██║         ██╔══██╗██╔══██╗██║   ██║╚════██║██╔══██║
██║     ██║██╔╝ ██╗███████╗███████╗    ██████╔╝██║  ██║╚██████╔╝███████║██║  ██║
╚═╝     ╚═╝╚═╝  ╚═╝╚══════╝╚══════╝    ╚═════╝ ╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚═╝  ╚═╝
]],
					keys = {
						{ icon = " ", key = "f", desc = "Find File", action = function() require("fff").find_files() end },
						{ icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
						{ icon = " ", key = "g", desc = "Find Text", action = function() require("fff").live_grep() end },
						{ icon = " ", key = "r", desc = "Recent Files", action = ":lua Snacks.dashboard.pick('oldfiles')" },
						{ icon = " ", key = "c", desc = "Config", action = ":lua Snacks.dashboard.pick('files', {cwd = vim.fn.stdpath('config')})" },
						{ icon = " ", key = "s", desc = "Restore Session", section = "session" },
						{ icon = "󰒲 ", key = "L", desc = "Lazy", action = ":Lazy", enabled = package.loaded.lazy ~= nil },
						{ icon = " ", key = "q", desc = "Quit", action = ":qa" },
					},
				},
			},
			debug = { enabled = false },
			dim = { enabled = true },
			explorer = { enabled = true, jump = { close = true } },
			gh = { enabled = true },
			git = { enabled = true },
			gitbrowse = { enabled = false },
			image = { enabled = true },
			indent = { enabled = true },
			input = { enabled = true },
			keymap = { enabled = false },
			layout = { enabled = true },
			lazygit = { enabled = false },
			notifier = { enabled = true },
			notify = { enabled = true },
			picker = { enabled = true, exclude = { "vendor/*" } },
			profiler = { enabled = false },
			quickfile = { enabled = true },
			scope = { enabled = true },
			scratch = { enabled = true },
			scroll = { enabled = false },
			statuscolumn = { enabled = true },
			terminal = { enabled = true },
			toggle = { enabled = false },
			util = { enabled = false },
			win = { enabled = false },
			words = { enabled = true },
			zen = { enabled = true },
		},
		keys = {
			{
				"<leader><leader>",
				function()
					Snacks.picker.files({ hidden = true, ignored = true })
				end,
				desc = "Find All Files",
			},
			{
				"<Space>c",
				function()
					Snacks.picker.colorschemes()
				end,
				desc = "Colorschemes",
			},
			{
				"<Space>b",
				function()
					Snacks.picker.buffers()
				end,
				desc = "Buffers",
			},
			{
				"<Space>e",
				function()
					Snacks.explorer({
						hidden = vim.g.snacks_explorer_show_all or false,
						ignored = vim.g.snacks_explorer_show_all or false,
						actions = {
							toggle_show_all = function(picker)
								local new_state = not picker.opts.hidden
								picker.opts.hidden = new_state
								picker.opts.ignored = new_state
								vim.g.snacks_explorer_show_all = new_state
								picker:find()
							end,
						},
						win = {
							list = {
								keys = {
									["H"] = "toggle_show_all",
								},
							},
						},
					})
				end,
				desc = "File Explorer",
			},
			-- Quickfix navigation (for grep results and more)
			{
				"]q",
				"<cmd>cnext<cr>",
				desc = "Next Quickfix Item",
			},
			{
				"[q",
				"<cmd>cprev<cr>",
				desc = "Previous Quickfix Item",
			},
			{
				"]Q",
				"<cmd>clast<cr>",
				desc = "Last Quickfix Item",
			},
			{
				"[Q",
				"<cmd>cfirst<cr>",
				desc = "First Quickfix Item",
			},
			{
				"<leader>q",
				function()
					local qf_exists = false
					for _, win in pairs(vim.fn.getwininfo()) do
						if win.quickfix == 1 then
							qf_exists = true
							break
						end
					end
					if qf_exists then
						vim.cmd("cclose")
					else
						vim.cmd("copen")
					end
				end,
				desc = "Toggle Quickfix List",
			},
			{
				"gd",
				function()
					Snacks.picker.lsp_definitions()
				end,
				desc = "Goto Definition",
			},
			{
				"gD",
				function()
					Snacks.picker.lsp_declarations()
				end,
				desc = "Goto Declaration",
			},
			{
				"gr",
				function()
					Snacks.picker.lsp_references()
				end,
				nowait = true,
				desc = "References",
			},
			{
				"gI",
				function()
					Snacks.picker.lsp_implementations()
				end,
				desc = "Goto Implementation",
			},
			{
				"gy",
				function()
					Snacks.picker.lsp_type_definitions()
				end,
				desc = "Goto T[y]pe Definition",
			},
			{
				"<Space>s",
				function()
					Snacks.picker.lsp_symbols()
				end,
				desc = "LSP Symbols",
			},
			{
				"<Space>S",
				function()
					Snacks.picker.lsp_workspace_symbols()
				end,
				desc = "LSP Workspace Symbols",
			},
			{
				"<Space>d",
				function()
					Snacks.picker.diagnostics_buffer()
				end,
				desc = "Diagnostics",
			},
			{
				"<Space>D",
				function()
					Snacks.picker.diagnostics()
				end,
				desc = "Workspace Diagnostics",
			},
			{
				"]]",
				function()
					Snacks.words.jump(vim.v.count1)
				end,
				desc = "Next Reference",
				mode = { "n", "t" },
			},
			{
				"[[",
				function()
					Snacks.words.jump(-vim.v.count1)
				end,
				desc = "Prev Reference",
				mode = { "n", "t" },
			},
			{
				"<leader>z",
				function()
					Snacks.zen()
				end,
				desc = "Toggle Zen Mode",
			},
		},
		init = function()
			vim.api.nvim_create_autocmd("User", {
				pattern = "VeryLazy",
				callback = function()
					-- Setup some globals for debugging (lazy-loaded)
					_G.dd = function(...)
						Snacks.debug.inspect(...)
					end
					_G.bt = function()
						Snacks.debug.backtrace()
					end
					vim.print = _G.dd -- Override print to use snacks for `:=` command

					-- Create some toggle mappings
					Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>us")
					Snacks.toggle.option("wrap", { name = "Wrap" }):map("<leader>uw")
					Snacks.toggle.option("relativenumber", { name = "Relative Number" }):map("<leader>uL")
					Snacks.toggle.diagnostics():map("<leader>ud")
					Snacks.toggle.line_number():map("<leader>ul")
					Snacks.toggle
						.option("conceallevel", { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2 })
						:map("<leader>uc")
					Snacks.toggle.treesitter():map("<leader>uT")
					Snacks.toggle
						.option("background", { off = "light", on = "dark", name = "Dark Background" })
						:map("<leader>ub")
					Snacks.toggle.inlay_hints():map("<leader>uh")
					Snacks.toggle.indent():map("<leader>ug")
					Snacks.toggle.dim():map("<leader>uD")
				end,
			})
		end,
	},
}
