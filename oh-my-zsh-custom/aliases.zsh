# General aliases

alias ls='ls -lsahFG'

## Update tree command to also copy to clipboard
ctree() {
    (
        echo "Here's my tree:"
        echo "pwd: $(pwd)"
        echo "> tree -I '.ruff_cache|data|node_modules|.ve|.venv|.git|.cache|__pycache__|.pytest_cache|.idea|.vscode' -L $1 -a"
        echo ""
        tree -I ".ruff_cache|data|node_modules|.ve|.venv|.git|.cache|__pycache__|.pytest_cache|.idea|.vscode" -L $1 -a
    ) | tee >(pbcopy)
    echo -e "\033[32mCopied to clipboard!\033[0m"
}

# Make aliases
alias mk='make'
mkt() {
    make "$@" tmux-dev
}

## Make down alias - tries make stop-local first, falls back to make down
mkd() {
    if make -n stop-local >/dev/null 2>&1; then
        make stop-local
    else
        make down
    fi
}

# Language aliases
alias prp='poetry run python'

# Claude
alias cc='claude'
alias cc-plan='claude --permission-mode plan'
alias cc-deep="CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1 claude"
alias ccr='claude --resume'
alias cr='claude-restore'
alias crcmux='claude-restore-cmux'

# IDE aliases

alias c='code .'
alias o='open .'
alias charm="open -a Pycharm ."

# Docker aliases

alias dcd='docker compose down'
alias dcu='docker compose up -d --build'
alias dps='docker ps'
alias dpsp='docker ps --format "table {{.Names}}\t{{.Ports}}"'

# Env Var aliases

srcexp() {
    if [[ -f "$1" ]]; then
        while IFS= read -r line || [[ -n "$line" ]]; do
            # Trim whitespace
            line="${line#"${line%%[![:space:]]*}"}"  # Remove leading whitespace
            line="${line%"${line##*[![:space:]]}"}"  # Remove trailing whitespace
            
            # Skip empty lines and comments
            [[ -z "$line" || "$line" =~ ^# ]] && continue
            # Skip lines that don't contain '='
            [[ "$line" =~ = ]] || continue
            
            # Remove 'export ' prefix if it exists
            line="${line#export }"
            
            # Split on first '=' to get name and value
            var_name="${line%%=*}"
            var_value="${line#*=}"
            
            # Export with variable expansion
            eval "export $var_name=\"$var_value\""
        done < "$1"
        echo "Exported variables from: $1"
    else
        echo "Error: File '$1' not found"
    fi
}
