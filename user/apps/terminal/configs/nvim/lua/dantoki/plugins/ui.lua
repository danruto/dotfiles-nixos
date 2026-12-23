return {
	-- {
	-- 	"nvim-pack/nvim-spectre",
	-- 	opts = {
	-- 		open_cmd = "noswapfile vnew",
	-- 	},
	-- },
	{
		"MeanderingProgrammer/render-markdown.nvim",
		ft = { "markdown" },
		dependencies = {
			"nvim-treesitter/nvim-treesitter",
			"echasnovski/mini.nvim",
		},
		opts = {
			file_types = { "markdown" },
		},
	},
}
