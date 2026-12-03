set number
set relativenumber
set expandtab
set tabstop=4
set shiftwidth=4
set smartindent
syntax on
set mouse=a
set background=dark

set incsearch       " Show search results as you type
set hlsearch        " Highlight search results
set ignorecase      " Case insensitive searching
set smartcase       " ... unless search contains uppercase
set cursorline      " Highlight the current line
set showcmd         " Show partially typed commands
set wildmenu        " Visual autocomplete for command menu
" Use system clipboard only when this Vim was built with +clipboard
if has('clipboard') | set clipboard=unnamedplus | endif
