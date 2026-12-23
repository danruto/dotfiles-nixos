return {
	{
		"lewis6991/gitsigns.nvim",
		ft = "gitcommit",
		event = { "BufReadPost", "BufNewFile" },
		dependencies = "nvim-lua/plenary.nvim",
		opts = {
			signs = {
				add = { text = "│" },
				change = { text = "│" },
				delete = { text = "" },
				topdelete = { text = "‾" },
				changedelete = { text = "~" },
			},
		},
	},
	{
		"NeoGitOrg/neogit",
		keys = {
			{ "<Space>gs", "<cmd>Neogit<cr>", desc = "Neogit" },
		},
		dependencies = {
			"nvim-lua/plenary.nvim",
			"sindrets/diffview.nvim",
		},
		opts = {
			integrations = { diffview = true },
			disable_commit_confirmation = true,
			mappings = { status = { [">"] = "Toggle" } },
		},
	},
}
