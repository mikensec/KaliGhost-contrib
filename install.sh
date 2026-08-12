#!/bin/bash
# https://github.com/StrinGhost
# Fixed for Kali Linux (kali-rolling): gh is not in Kali apt; neovim tarball
# extracts to nvim-linux-x86_64; bat ships as batcat; wallpaper unzip flags.

# Colors
OK="$(tput setaf 2 bold)[OK]"
ERROR="$(tput setaf 1 bold)[ERROR]"
WARN="$(tput setaf 5 bold)[WARN]"
CAT="$(tput setaf 6 bold)[ACTION]"
RESET="$(tput sgr0)"

RED=$(tput setaf 203 bold)
CYAN=$(tput setaf 6 bold)
MAUVE="\e[38;2;203;166;247;1m"

LOG_FILE='kalighost.out'
BIN_PATH='/usr/local/bin'
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

# Check if running as root
if [[ $EUID -eq 0 ]]; then
  echo -e "${ERROR} This script should not be executed as root! Exiting...${RESET}"
  exit 1
fi

clear

# Welcome message
WELCOME="${CYAN}
######################################################
#  ____ ____ ____                                    #
#    ╭━━━┳━━━╮  ${RED}StrinGhost${CYAN}                           #
#    ┃╭━╮┃╭━╮┃                                       #
#    ┃╰━━┫┃╱╰╯  ${RED}https://www.github.com/StrinGhost${CYAN}    #
#    ╰━━╮┃┃╭━╮  ${RED}https://www.reddit.com/u/StrinGhost${CYAN}  #
#    ┃╰━╯┃╰┻━┃  ${RED}https://x.com/StrinGhost${CYAN}             #
#    ╰━━━┻━━━╯                                       #
######################################################${RESET}"
echo "$WELCOME"
echo
echo -e "${RED}Welcome to StrinGhost's KaliGhost Install Script!${RESET}"
echo
echo -e "${RED}ATTENTION: ${MAUVE}Run a full system update and reboot first! (Highly Recommended)${RESET}"
echo
echo -e "${RED}NOTE: ${CYAN}After installation, all outputs and errors are saved to '$LOG_FILE'.${RESET}"
echo
echo -e "${RED}NOTE: ${CYAN}If you are installing on a VM, enable 3D acceleration to avoid issues.${RESET}"
echo

read -p "${CYAN}Would you like to proceed? (y/n): ${RESET}" proceed
if [[ $proceed != "y" && $proceed != "Y" ]]; then
  echo "Installation aborted."
  exit 1
fi

# Helper functions
colorize_prompt() {
  local color="$1"
  local message="$2"
  echo -e "${color} ${message}${RESET}"
  echo -e "${color} ${message}${RESET}" >> "$LOG_FILE"
}

cmd_exec() {
  local cmd=("$@")
  colorize_prompt "${RED}" "Executing: ${cmd[*]}"
  local output
  local status
  output="$("${cmd[@]}" 2>&1)"
  status=$?
  echo "$output" >> "$LOG_FILE"
  if [[ $status -ne 0 ]]; then
    colorize_prompt "${ERROR}" "Command '${cmd[*]}' failed to execute."
    return "$status"
  fi
  return 0
}

echo -e "$WELCOME\n\n" > "$LOG_FILE"

# Check sudo privileges
if sudo -n true 2>/dev/null; then
  colorize_prompt "${OK}" "Sudo privileges detected."
elif sudo -v; then
  colorize_prompt "${CAT}" "Password accepted. Granting sudo permissions."
else
  colorize_prompt "${ERROR}" "Sudo privileges not granted."
  exit 1
fi

# Keep sudo alive during long installs
sudo -v
(
  while true; do
    sudo -n true
    sleep 50
    kill -0 "$$" || exit
  done
) 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT

# Install dependencies (gh is NOT in Kali repos — installed separately below)
colorize_prompt "${CAT}" "Installing packages and dependencies..."
cmd_exec sudo apt update -y
if ! cmd_exec sudo apt-get install -y zsh python3 npm arandr flameshot arc-theme feh i3 polybar picom \
  lxappearance python3-pip curl rofi kitty unclutter-xfixes unzip betterlockscreen wtmpdb \
  bat eza net-tools fzf tmux btop ripgrep zoxide xclip sassc wget git; then
  colorize_prompt "${ERROR}" "Failed to install required packages. See '$LOG_FILE' for details."
  exit 1
fi

# Debian/Kali ship bat as batcat. /usr/sbin/bat is bacula — always prefer batcat.
if command -v batcat >/dev/null 2>&1; then
  colorize_prompt "${CAT}" "Linking batcat -> bat (overrides bacula /usr/sbin/bat)..."
  mkdir -p "$HOME/.local/bin"
  ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
  cmd_exec sudo ln -sf "$(command -v batcat)" "$BIN_PATH/bat" || colorize_prompt "${WARN}" "Could not write $BIN_PATH/bat; using ~/.local/bin/bat instead."
fi

# GitHub CLI (gh) — not packaged in Kali; install from official release .deb
if ! command -v gh >/dev/null 2>&1; then
  colorize_prompt "${CAT}" "Installing GitHub CLI (gh)..."
  ARCH="$(dpkg --print-architecture)"
  GH_VER="$(curl -fsSL https://api.github.com/repos/cli/cli/releases/latest | grep -oP '"tag_name":\s*"v\K[0-9.]+' | head -1)"
  GH_DEB="gh_${GH_VER}_linux_${ARCH}.deb"
  GH_OK=0
  if [[ -n "$GH_VER" ]] && cmd_exec wget -q "https://github.com/cli/cli/releases/download/v${GH_VER}/${GH_DEB}" -O "$GH_DEB"; then
    if cmd_exec sudo dpkg -i "$GH_DEB"; then
      GH_OK=1
    else
      cmd_exec sudo apt-get install -f -y && command -v gh >/dev/null 2>&1 && GH_OK=1
    fi
    rm -f "$GH_DEB"
  fi
  if [[ $GH_OK -eq 1 ]]; then
    colorize_prompt "${OK}" "GitHub CLI installed."
  else
    colorize_prompt "${WARN}" "Direct gh download failed; trying official GitHub apt repo..."
    cmd_exec sudo mkdir -p -m 755 /etc/apt/keyrings
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
    cmd_exec sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
    cmd_exec sudo apt update -y
    cmd_exec sudo apt-get install -y gh || colorize_prompt "${WARN}" "gh install skipped; continuing without it."
  fi
fi

# Obsidian installation
if ! dpkg -l | grep -q '^ii[[:space:]]\+obsidian'; then
  colorize_prompt "${CAT}" "Installing Obsidian..."
  OBSIDIAN_DEB="obsidian_1.8.10_amd64.deb"
  if cmd_exec wget -q "https://github.com/obsidianmd/obsidian-releases/releases/download/v1.8.10/${OBSIDIAN_DEB}"; then
    cmd_exec sudo dpkg -i "$OBSIDIAN_DEB" || true
    cmd_exec sudo apt-get install -f -y
    rm -f "$OBSIDIAN_DEB"
    colorize_prompt "${OK}" "Obsidian installed."
  else
    colorize_prompt "${WARN}" "Obsidian download failed; skipping."
  fi
fi

mkdir -p ~/Pictures/screenshots # FlameShot
sudo mkdir -p /usr/share/fonts/nerd-fonts/JetBrainsMono

# Fonts setup
colorize_prompt "${CAT}" "Setting up JetBrainsMono Nerd Font..."
if ! fc-list | grep -qi "JetBrainsMono"; then
  if cmd_exec wget -q https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip; then
    cmd_exec sudo unzip -qo JetBrainsMono.zip -d /usr/share/fonts/nerd-fonts/JetBrainsMono
    rm -f JetBrainsMono.zip
    cmd_exec sudo fc-cache -f
    colorize_prompt "${OK}" "JetBrainsMono installed."
  else
    colorize_prompt "${WARN}" "JetBrainsMono download failed; skipping."
  fi
fi

# Dotfiles and scripts
colorize_prompt "${CAT}" "Copying configuration files..."
mkdir -p ~/.config

cp -r config/* ~/.config/
cp chbg ~/.chbg
chmod +x ~/.chbg
cp -r images ~/.images
sudo cp copy "$BIN_PATH/copy"
sudo chmod +x "$BIN_PATH/copy"

# Configure Betterlockscreen
colorize_prompt "${CAT}" "Configuring betterlockscreen..."
if command -v betterlockscreen >/dev/null 2>&1; then
  cmd_exec betterlockscreen -u ~/.images/space.jpg || colorize_prompt "${WARN}" "betterlockscreen config failed (needs i3lock/ImageMagick deps)."
else
  colorize_prompt "${WARN}" "betterlockscreen not found; skipping."
fi

# Install tpm and Configure tmux
if [ ! -d "$HOME/.tmux/plugins/tpm" ]; then
  colorize_prompt "${CAT}" "Setting up Tmux TPM"
  cmd_exec git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
  if [ -f "$HOME/.tmux/plugins/tpm/scripts/install_plugins.sh" ]; then
    cmd_exec bash "$HOME/.tmux/plugins/tpm/scripts/install_plugins.sh"
  fi
fi

# GreenClip
if [ ! -f "$BIN_PATH/greenclip" ]; then
  colorize_prompt "${CAT}" "Installing GreenClip..."
  if cmd_exec wget -q https://github.com/erebe/greenclip/releases/download/v4.2/greenclip -O greenclip; then
    chmod +x greenclip
    sudo mv greenclip "$BIN_PATH/greenclip"
  else
    colorize_prompt "${WARN}" "GreenClip download failed; skipping."
    rm -f greenclip
  fi
fi

# Install Neovim with NvChad
# Official tarball extracts to nvim-linux-x86_64/ (not nvim-linux64/)
if [ ! -f "$BIN_PATH/nvim" ] && [ ! -x /usr/local/bin/nvim ]; then
  colorize_prompt "${CAT}" "Installing NeoVim..."
  NVIM_TAR="nvim-linux-x86_64.tar.gz"
  NVIM_DIR="nvim-linux-x86_64"
  if cmd_exec wget -q "https://github.com/neovim/neovim/releases/latest/download/${NVIM_TAR}" -O "$NVIM_TAR"; then
    tar -xzf "$NVIM_TAR"
    if [ -d "$NVIM_DIR" ]; then
      sudo cp -r "$NVIM_DIR"/* /usr/local/
      rm -rf "$NVIM_TAR" "$NVIM_DIR"
      colorize_prompt "${OK}" "NeoVim installed."
    else
      colorize_prompt "${ERROR}" "Unexpected Neovim archive layout; expected directory '$NVIM_DIR'."
      rm -rf "$NVIM_TAR"
    fi
  else
    colorize_prompt "${WARN}" "Neovim download failed; skipping."
  fi

  if command -v nvim >/dev/null 2>&1 || [ -x /usr/local/bin/nvim ]; then
    colorize_prompt "${CAT}" "Installing NvChad Starter..."
    rm -rf ~/.config/nvim
    cmd_exec git clone https://github.com/NvChad/starter ~/.config/nvim
  fi
fi

# Install Oh My Posh (always refresh zshrc)
colorize_prompt "${CAT}" "Setting Up Zsh..."
if [ ! -f "$BIN_PATH/oh-my-posh" ]; then
  curl -fsSL https://ohmyposh.dev/install.sh | sudo bash -s -- -d "$BIN_PATH/"
fi
cp zshrc ~/.zshrc

# Final cleanup and reboot prompt
cmd_exec sudo apt autoremove -y
clear

colorize_prompt "${MAUVE}" "KaliGhost installation completed!"

read -p "${CAT} Would you like to install Additional Wallpapers? (y/n): " WALL
if [[ $WALL =~ ^[Yy]$ ]]; then
  if cmd_exec wget -q https://github.com/StrinGhost/Wallpaper-Collection/releases/download/latest/Wallpaper-Collection.zip; then
    mkdir -p "$HOME/.images"
    # Fixed: -o overwrites, -d sets destination (was previously -d -o which broke unzip)
    cmd_exec unzip -qo Wallpaper-Collection.zip -d "$HOME/.images/"
    rm -f Wallpaper-Collection.zip
    colorize_prompt "${OK}" "Installed Wallpapers Successfully."
  else
    colorize_prompt "${WARN}" "Wallpaper download failed; skipping."
  fi
fi

read -p "${CAT} Would you like to reboot now? (y/n): " reboot_ans
if [[ $reboot_ans =~ ^[Yy]$ ]]; then
  sudo reboot
else
  colorize_prompt "${MAUVE}" "Manual reboot required."
fi
