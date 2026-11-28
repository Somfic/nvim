require('options')
require('keybindings')
require('commands')

require('autocmd.auto_save')
require('autocmd.auto_create_directory')
require('autocmd.quit_with_q')
require('autocmd.schedule_hints')
require('graphql_schema')

-- setup lazyvim
local lazy = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazy) then
  vim.fn.system({
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazy,
  })
end
vim.opt.rtp:prepend(lazy)
require("lazy").setup({
  spec = {
    { import = "plugins" },
    { import = "ui.plugins" },
  },
  ui = { border = "rounded" },
  rocks = { enabled = false }, -- no plugin here needs luarocks
  performance = {
    rtp = {
      disabled_plugins = {
        "gzip",
        "tarPlugin",
        "tohtml",
        "tutor",
        "zipPlugin",
      },
    },
  },
})

require('ui.kitty') -- before ui.theme, so it sees the first ThemeApplied
require('ui.theme')
require('ui.font')
require('ui.settings')
require('ui.flash')
require('terminal')
