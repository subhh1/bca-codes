# bca-codes

Lightweight Ubuntu package installer for distributing and viewing BCA C Programming Practical Slip Solutions (`codes.txt`) directly in the terminal.

## Requirements

- Ubuntu Linux (or any standard Linux distribution with `bash` and `curl`)
- Internet connection
- **No `sudo` or root access required**

If `curl` is not installed on Ubuntu:

```bash
sudo apt update && sudo apt install -y curl
```

## Installation

Replace `GITHUB_USERNAME` with the repository owner's GitHub username and run:

```bash
curl -fsSL https://raw.githubusercontent.com/GITHUB_USERNAME/bca-codes/main/install.sh | bash
```

### What the installer does

1. Downloads `codes.txt` over HTTPS and verifies it is a non-empty plain-text file.
2. Saves `codes.txt` to `~/.local/share/bca-codes/codes.txt`.
3. Installs the `bcacodes` command to `~/.local/bin/bcacodes`.
4. If `~/.local/bin` is not already in your `PATH`, safely appends a marked block (`# >>> bca-codes PATH >>>`) to `~/.bashrc` (and `~/.bash_profile` or `~/.profile` if needed) so `bcacodes` works automatically in newly opened terminals.

To use `bcacodes` immediately in the **same** terminal session if `~/.local/bin` was not previously in your `PATH`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

## Usage

Display the complete `codes.txt` file in your terminal:

```bash
bcacodes
```

View usage instructions:

```bash
bcacodes --help
```

Print the path to the installed `codes.txt` file:

```bash
bcacodes --path
```

Pipe to a pager such as `less` if you want to scroll through the solutions:

```bash
bcacodes | less
```

## Uninstallation

Remove `bca-codes` cleanly with a single command:

```bash
curl -fsSL https://raw.githubusercontent.com/GITHUB_USERNAME/bca-codes/main/uninstall.sh | bash
```

### What the uninstaller does

- Removes `~/.local/share/bca-codes/codes.txt` and `~/.local/share/bca-codes/` (only if empty of unrelated files).
- Removes `~/.local/bin/bcacodes` (only if managed by `bca-codes`).
- Removes the `# >>> bca-codes PATH >>>` block from shell startup files (`~/.bashrc`, `~/.profile`, `~/.bash_profile`, `~/.zshrc`), leaving all other configuration intact.
- Removes any leftover `bca-codes` temporary files.
- Never uses `sudo` or the trash/recycle bin.

## Repository Structure

```text
bca-codes/
├── install.sh
├── uninstall.sh
├── codes.txt
├── README.md
└── LICENSE
```

## License

This project is licensed under the [MIT License](LICENSE).
