-- Space as the "leader" key (used for custom shortcuts)
vim.g.mapleader = " "

---------------------------------------------------------------------------
-- Basic editor options
---------------------------------------------------------------------------
vim.opt.number = true          -- show line numbers
vim.opt.relativenumber = true  -- show distance to other lines (makes 5dd, 3j etc. easy)
vim.opt.cursorline = true      -- highlight the line the cursor is on
vim.opt.scrolloff = 8          -- keep 8 lines visible above/below the cursor
vim.opt.ignorecase = true      -- case-insensitive search...
vim.opt.smartcase = true       -- ...unless the search contains a capital letter
vim.opt.splitright = true      -- vertical splits open to the right
vim.opt.splitbelow = true      -- horizontal splits open below
vim.opt.clipboard = "unnamedplus" -- yank/paste use the system clipboard
vim.opt.undofile = true        -- keep undo history after closing a file
vim.opt.updatetime = 250       -- faster updates (git signs etc.)
vim.opt.signcolumn = "yes"     -- always show the sign column so text doesn't jump

-- Tab and indentation
vim.opt.expandtab = true   -- Tab inserts spaces instead of a tab character
vim.opt.tabstop = 2        -- a tab character is displayed as 2 columns
vim.opt.shiftwidth = 2     -- indent with >> / << and auto-indent uses 2 spaces
vim.opt.softtabstop = 2    -- Tab/Backspace in insert mode move by 2 spaces
vim.opt.smartindent = true -- auto-indent new lines sensibly

---------------------------------------------------------------------------
-- Keymaps
---------------------------------------------------------------------------
-- Move between windows (e.g. tree and file) with Ctrl+h / Ctrl+l
vim.keymap.set("n", "<C-h>", "<C-w>h", { desc = "Move to left window" })
vim.keymap.set("n", "<C-l>", "<C-w>l", { desc = "Move to right window" })

-- Press Esc to clear search highlighting
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<cr>", { desc = "Clear search highlight" })

-- Esc leaves terminal mode in ALL terminals (so you can scroll, copy, or press q to hide).
-- Exception: lazygit, which needs Esc itself.
vim.keymap.set("t", "<Esc>", function()
  if vim.api.nvim_buf_get_name(0):match("lazygit") then
    return "<Esc>"
  end
  return [[<C-\><C-n>]]
end, { expr = true, desc = "Leave terminal mode" })

-- Shift+Enter inside terminals: send a line feed (same as Ctrl+J), which Claude Code,
-- Codex and similar tools treat as "new line" instead of "send message".
-- (Neovim's terminal otherwise passes Shift+Enter on as a plain Enter.)
vim.keymap.set("t", "<S-CR>", function()
  vim.api.nvim_chan_send(vim.b.terminal_job_id, "\n")
end, { desc = "New line (Shift+Enter) in terminal apps" })

---------------------------------------------------------------------------
-- Repo-wide git status for the statusline:
--   *  = modified/staged changes   ?  = untracked files   ✓  = clean
-- Runs asynchronously and only on certain events, so it never slows typing.
---------------------------------------------------------------------------
local git_repo_status = ""

local function update_git_repo_status()
  vim.system({ "git", "status", "--porcelain" }, { text = true, cwd = vim.fn.getcwd() }, function(res)
    if res.code ~= 0 then
      git_repo_status = "" -- not a git repo
    else
      local dirty, untracked = false, false
      for line in (res.stdout or ""):gmatch("[^\n]+") do
        if line:sub(1, 2) == "??" then untracked = true else dirty = true end
      end
      if not dirty and not untracked then
        git_repo_status = "✓"
      else
        git_repo_status = (dirty and "*" or "") .. (untracked and "?" or "")
      end
    end
    vim.schedule(function()
      pcall(function() require("lualine").refresh() end)
    end)
  end)
end

vim.api.nvim_create_autocmd({ "VimEnter", "BufWritePost", "FocusGained", "DirChanged" }, {
  callback = update_git_repo_status,
})

-- Refresh git status, reload changed files and refresh the tree
local function refresh_after_terminal()
  update_git_repo_status()
  vim.cmd("checktime") -- reload open files that changed on disk (e.g. after checkout)
  pcall(function()
    require("neo-tree.sources.manager").refresh("filesystem")
  end)
end

-- When a terminal process exits (lazygit, or `exit` in a shell)
vim.api.nvim_create_autocmd("TermClose", {
  callback = function() vim.schedule(refresh_after_terminal) end,
})

-- When a toggleterm window is hidden (Space tt, Ctrl+q, Esc/q) but the shell keeps running
vim.api.nvim_create_autocmd("BufWinLeave", {
  pattern = "term://*toggleterm#*",
  callback = function() vim.schedule(refresh_after_terminal) end,
})

---------------------------------------------------------------------------
-- LSP: diagnostics display and keymaps (active when a language server attaches)
-- Built-in defaults you also get: K = hover docs, grn = rename, gra = code action,
-- grr = references, gri = implementation, [d / ]d = previous/next diagnostic
---------------------------------------------------------------------------
vim.diagnostic.config({
  virtual_text = true,   -- show errors/warnings at the end of the line
  severity_sort = true,  -- errors before warnings
  float = { border = "rounded" },
})

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local function map(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
    end
    map("gd", vim.lsp.buf.definition, "Go to definition")
    map("gD", vim.lsp.buf.declaration, "Go to declaration")
    map("<leader>rn", vim.lsp.buf.rename, "Rename symbol")
    map("<leader>ca", vim.lsp.buf.code_action, "Code action")
    map("<leader>d", vim.diagnostic.open_float, "Show error under cursor")
    map("<leader>fs", "<cmd>Telescope lsp_document_symbols<cr>", "Find symbols in file")
    map("<leader>fd", "<cmd>Telescope diagnostics<cr>", "List all errors/warnings")
  end,
})

---------------------------------------------------------------------------
-- Install lazy.nvim (plugin manager) automatically if missing
---------------------------------------------------------------------------
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none", "--branch=stable",
    "https://github.com/folke/lazy.nvim.git", lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

---------------------------------------------------------------------------
-- Plugins
---------------------------------------------------------------------------
require("lazy").setup({
  -- Colorscheme (loaded first)
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      vim.cmd.colorscheme("tokyonight-night") -- also: tokyonight-storm, -moon, -day
    end,
  },

  -- Shows available shortcuts after pressing Space (or other prefixes)
  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    opts = {
      spec = {
        { "<leader>f", group = "Find" },
        { "<leader>g", group = "Git" },
        { "<leader>h", group = "Git changes (hunks)" },
        { "<leader>c", group = "Code" },
        { "<leader>r", group = "Rename" },
        { "<leader>t", group = "Terminal" },
      },
    },
 },

 -- Dropbar: enables dropbar functionality
 {
    'Bekaboo/dropbar.nvim',
    -- optional, but required for fuzzy finder support
    dependencies = {
      'nvim-telescope/telescope-fzf-native.nvim',
      build = 'make'
    },
    config = function()
      local dropbar_api = require('dropbar.api')
      vim.keymap.set('n', '<Leader>;', dropbar_api.pick, { desc = 'Pick symbols in winbar' })
      vim.keymap.set('n', '[;', dropbar_api.goto_context_start, { desc = 'Go to start of current context' })
      vim.keymap.set('n', '];', dropbar_api.select_next_context, { desc = 'Select next context' })
    end
  },

  -- Mason: installs language servers (and later formatters/linters)
  {
    "mason-org/mason.nvim",
    opts = {},
  },

  -- Connects Mason with Neovim's built-in LSP and enables installed servers
  {
    "mason-org/mason-lspconfig.nvim",
    dependencies = { "mason-org/mason.nvim", "neovim/nvim-lspconfig" },
    opts = {
      -- Language servers to install automatically
      ensure_installed = {
        "ts_ls",   -- TypeScript / JavaScript
        "eslint",  -- ESLint warnings as diagnostics
        "jsonls",  -- JSON
        "html",    -- HTML
        "cssls",   -- CSS
        "lua_ls",  -- Lua (for editing this config)
      },
    },
    config = function(_, opts)
      -- Make the Lua server understand Neovim's `vim` global
      vim.lsp.config("lua_ls", {
        settings = { Lua = { diagnostics = { globals = { "vim" } } } },
      })
      require("mason-lspconfig").setup(opts)
    end,
  },

  -- Autocompletion menu
  {
    "saghen/blink.cmp",
    version = "1.*", -- uses a prebuilt release binary
    event = "InsertEnter",
    opts = {
      keymap = { preset = "enter" }, -- Enter accepts, Ctrl+n/Ctrl+p (or arrows) move
      completion = {
        documentation = { auto_show = true, auto_show_delay_ms = 300 },
      },
      signature = { enabled = true }, -- show function parameters while typing
      sources = { default = { "lsp", "path", "snippets", "buffer" } },
    },
  },

  -- File tree
  {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    dependencies = {
      "nvim-lua/plenary.nvim",
      "MunifTanjim/nui.nvim",
      "nvim-tree/nvim-web-devicons", -- icons, needs a Nerd Font
    },
    keys = {
      { "<leader>e", "<cmd>Neotree toggle<cr>", desc = "Toggle file tree" },
    },
    opts = {
      filesystem = {
        follow_current_file = { enabled = true },
        use_libuv_file_watcher = true, -- refresh tree when files change on disk
        filtered_items = {
          hide_dotfiles = false,   -- show .env, .gitignore, .github/ etc.
          hide_gitignored = false, -- show files ignored by git (dimmed)
          never_show = { ".DS_Store" },
        },
        window = {
          mappings = {
            ["<bs>"] = "none", -- don't navigate up with Backspace
          },
        },
      },
    },
  },

  -- Fuzzy finder
  {
    "nvim-telescope/telescope.nvim",
    dependencies = {
      "nvim-lua/plenary.nvim",
      { "nvim-telescope/telescope-fzf-native.nvim", build = "make" }, -- faster sorting
    },
    cmd = "Telescope",
    keys = {
      { "<leader>ff", "<cmd>Telescope find_files<cr>", desc = "Find files" },
      { "<leader>fg", "<cmd>Telescope live_grep<cr>", desc = "Search text in project" },
      { "<leader>fw", "<cmd>Telescope grep_string<cr>", desc = "Search word under cursor" },
      { "<leader>fb", "<cmd>Telescope buffers<cr>", desc = "Open files (buffers)" },
      { "<leader>fr", "<cmd>Telescope oldfiles<cr>", desc = "Recent files" },
      { "<leader>fh", "<cmd>Telescope help_tags<cr>", desc = "Search Neovim help" },
      { "<leader>/", "<cmd>Telescope current_buffer_fuzzy_find<cr>", desc = "Search in current file" },
    },
    config = function()
      require("telescope").setup({})
      pcall(require("telescope").load_extension, "fzf")
    end,
  },

  -- Treesitter: better syntax highlighting and indentation
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    lazy = false, -- does not support lazy-loading
    build = ":TSUpdate",
    config = function()
      -- Parsers to install (add your languages here, or run :TSInstall <lang>)
      require("nvim-treesitter").install({
        "lua", "vim", "vimdoc", "bash", "json", "yaml", "toml",
        "markdown", "markdown_inline", "html", "css",
        "javascript", "typescript", "tsx", "python", "sql",
      })

      -- Turn on treesitter highlighting + indentation for any file
      -- whose language has a parser installed
      vim.api.nvim_create_autocmd("FileType", {
        callback = function(args)
          if pcall(vim.treesitter.start, args.buf) then
            vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
          end
        end,
      })
    end,
  },

  -- Terminals in floating windows that keep running when hidden
  {
    "akinsho/toggleterm.nvim",
    version = "*",
    cmd = { "ToggleTerm", "TermSelect" }, -- commands work before first use
    keys = {
      -- Space tt toggles the last used terminal; Space ts picks a specific one
      { "<leader>tt", "<cmd>ToggleTerm direction=float<cr>", desc = "Toggle last terminal" },
      {
        "<leader>tn",
        function()
          vim.ui.input({ prompt = "New terminal name (Enter to skip): " }, function(name)
            if name == nil then return end -- Esc cancels
            name = vim.trim(name) -- remove spaces at the start and end
            local terminals = require("toggleterm.terminal")
            -- hide any open terminal so the new one isn't stacked on top
            for _, t in ipairs(terminals.get_all()) do
              if t:is_open() then t:close() end
            end
            terminals.Terminal:new({
              direction = "float",
              display_name = name ~= "" and name or nil,
            }):open()
          end)
        end,
        desc = "New terminal",
      },
      {
        "<leader>tr",
        function()
          local all = require("toggleterm.terminal").get_all(true)
          local cur = vim.api.nvim_get_current_buf()
          -- the terminal you're in, else the one that's open, else the only one
          local term
          for _, t in ipairs(all) do
            if t.bufnr == cur then term = t end
          end
          if not term then
            for _, t in ipairs(all) do
              if t:is_open() then term = t end
            end
          end
          if not term and #all == 1 then term = all[1] end
          if not term then
            vim.notify("Open the terminal you want to rename first", vim.log.levels.INFO)
            return
          end
          vim.ui.input({
            prompt = "Please set a name for the terminal: ",
            default = term.display_name,
          }, function(name)
            name = name and vim.trim(name) or ""
            if name == "" then return end -- Esc or empty cancels
            term.display_name = name
            -- update the title in the border if the terminal is visible
            if term.window and vim.api.nvim_win_is_valid(term.window) then
              pcall(vim.api.nvim_win_set_config, term.window, { title = " " .. name .. " ", title_pos = "center" })
            end
          end)
        end,
        desc = "Rename terminal",
      },
      { "<leader>th", "<cmd>exe v:count1 . 'ToggleTerm direction=horizontal'<cr>", desc = "Toggle terminal at bottom" },
      {
        "<leader>ts",
        function()
          local terminals = require("toggleterm.terminal")
          local all = terminals.get_all(true)
          if #all == 0 then
            vim.notify("No terminals running", vim.log.levels.INFO)
            return
          end
          vim.ui.select(all, {
            prompt = "Select a terminal:",
            format_item = function(t) return t.display_name or ("Terminal " .. t.id) end,
          }, function(choice)
            if not choice then return end -- Esc cancels
            for _, t in ipairs(all) do
              if t ~= choice and t:is_open() then t:close() end
            end
            if choice:is_open() then choice:focus() else choice:open() end
          end)
        end,
        desc = "Pick a running terminal",
      },
      { "<C-q>", "<cmd>exe v:count1 . 'ToggleTerm'<cr>", desc = "Toggle terminal" }, -- works before first use too
    },
    opts = {
      open_mapping = [[<C-q>]], -- Ctrl+q toggles the terminal from anywhere, even inside it
      direction = "float",
      persist_mode = false,      -- always reopen ready to type...
      start_in_insert = true,    -- ...in terminal mode
      float_opts = {
        border = "rounded",
        title_pos = "center", -- terminal name/number shown in the border
        width = function() return math.floor(vim.o.columns * 0.9) end,
        height = function() return math.floor(vim.o.lines * 0.85) end,
      },
    },
    config = function(_, opts)
      require("toggleterm").setup(opts)

      -- Keys inside toggleterm terminals only (the approach from the toggleterm README;
      -- the pattern keeps them away from lazygit and other terminals)
      vim.api.nvim_create_autocmd("TermOpen", {
        pattern = "term://*toggleterm#*",
        callback = function(args)
          local function map(mode, lhs, rhs, desc)
            vim.keymap.set(mode, lhs, rhs, { buffer = args.buf, desc = desc })
          end
          map("n", "q", "<cmd>ToggleTerm<cr>", "Hide terminal")
          map("t", "<C-q>", "<cmd>ToggleTerm<cr>", "Hide terminal")
        end,
      })
    end,
  },

  -- lazygit in a floating window
  {
    "kdheepak/lazygit.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    cmd = "LazyGit",
    keys = {
      { "<leader>gg", "<cmd>LazyGit<cr>", desc = "Open lazygit" },
    },
  },

  -- Git signs in the left column + hunk actions
  {
    "lewis6991/gitsigns.nvim",
    opts = {
      on_attach = function(bufnr)
        local gs = require("gitsigns")
        local function map(lhs, rhs, desc)
          vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = desc })
        end
        map("]h", function() gs.nav_hunk("next") end, "Next git change")
        map("[h", function() gs.nav_hunk("prev") end, "Previous git change")
        map("<leader>hp", gs.preview_hunk, "Preview git change")
        map("<leader>hr", gs.reset_hunk, "Undo git change (reset hunk)")
        map("<leader>hb", function() gs.blame_line({ full = true }) end, "Blame line")
      end,
    },
  },

  -- Statusline with branch and git status
  {
    "nvim-lualine/lualine.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      options = {
        theme = "auto",
        globalstatus = true, -- one statusline across all windows
      },
      sections = {
        lualine_a = { "mode" },
        lualine_b = {
          "branch",
          function() return git_repo_status end,
          {
            "diff",
            -- use gitsigns' numbers for the current file (+added ~changed -removed)
            source = function()
              local g = vim.b.gitsigns_status_dict
              if g then
                return { added = g.added, modified = g.changed, removed = g.removed }
              end
            end,
          },
        },
        lualine_c = { { "filename", path = 1 } }, -- path relative to project
        lualine_x = { "diagnostics", "filetype" },
        lualine_y = { "progress" },
        lualine_z = { "location" },
      },
    },
  },
})
