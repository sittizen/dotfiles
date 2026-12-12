return {
	"hmdfrds/focal.nvim",
	event = "VeryLazy",
	dependencies = {
		{
			"3rd/image.nvim",
			opts = { backend = "kitty", processor = "magick_cli" },
		},
	},
	opts = {},
	config = function(_, opts)
		if vim.env.HERDR_ENV == "1" then
			local terminal = require("focal.terminal")
			local detect = terminal.detect
			terminal.detect = function()
				local info = detect()
				info.terminal = "herdr"
				info.protocol = "kitty"
				info.has_graphics = true
				return info
			end
		end
		require("focal").setup(opts)
	end,
}
