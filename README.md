# bca-codes

Lightweight package installer for **Ubuntu Linux** and **Windows 10/11** to distribute and view BCA C Programming Practical Slip Solutions (`codes.txt`) directly in your terminal.

## Requirements

- **Ubuntu Linux:** `bash`, `curl`, internet connection (no `sudo` required)
  - If `curl` is missing: `sudo apt update && sudo apt install -y curl`
- **Windows 10/11:** PowerShell 5.1+ (built-in) or PowerShell 7+, internet connection (no Administrator privileges required)

---

## Installation

Replace `GITHUB_USERNAME` with the repository owner's GitHub username.

### Ubuntu Linux (Bash)

```bash
curl -fsSL https://raw.githubusercontent.com/GITHUB_USERNAME/bca-codes/main/install.sh | bash
```

- Installs `codes.txt` to `~/.local/share/bca-codes/codes.txt`
- Installs `bcacodes` to `~/.local/bin/bcacodes`
- Safely adds `~/.local/bin` to `~/.bashrc` (and `~/.bash_profile` or `~/.profile` if needed) using a marked block (`# >>> bca-codes PATH >>>`) if not already in `PATH`

To use `bcacodes` immediately in the **same** terminal session if `~/.local/bin` was not already on your `PATH`:

```bash
export PATH="$HOME/.local/bin:$PATH"
```

### Windows 10/11 (PowerShell)

```powershell
irm https://raw.githubusercontent.com/GITHUB_USERNAME/bca-codes/main/install.ps1 | iex
```

- Installs `codes.txt` to `%LOCALAPPDATA%\bca-codes\codes.txt`
- Installs `bcacodes.cmd` to `%LOCALAPPDATA%\bca-codes\bin\bcacodes.cmd`
- Safely adds `%LOCALAPPDATA%\bca-codes\bin` to your User `PATH` (`HKCU\Environment`) and updates the current PowerShell session `PATH` immediately

---

## Usage (Ubuntu & Windows)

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

---

## Uninstallation

Replace `GITHUB_USERNAME` with the repository owner's GitHub username.

### Ubuntu Linux (Bash)

```bash
curl -fsSL https://raw.githubusercontent.com/GITHUB_USERNAME/bca-codes/main/uninstall.sh | bash
```

### Windows 10/11 (PowerShell)

```powershell
irm https://raw.githubusercontent.com/GITHUB_USERNAME/bca-codes/main/uninstall.ps1 | iex
```

Both uninstallers remove only package-created files, empty package directories, package-specific temp files, and the package's `PATH` entry—without `sudo`/admin, without using the trash/recycle bin, and without touching unrelated files.

---

## Repository Structure

```text
bca-codes/
├── install.sh
├── uninstall.sh
├── install.ps1
├── uninstall.ps1
├── codes.txt
├── README.md
└── LICENSE
```

## License

This project is licensed under the [MIT License](LICENSE).
