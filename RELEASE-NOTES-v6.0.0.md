# Project GitHub Uploader v6.0.0

First public release of the V6 Windows GitHub project uploader.

## What's included

- Windows PowerShell 5.1 uploader and double-click launchers.
- GitHub repository creation, commit, and push workflow.
- Private repository creation by default.
- Optional public repository creation with `-PublicRepo`.
- Exact artifact-name/build-version duplicate detection for downloaded GitHub Actions artifacts.
- Documentation, MIT license, contribution guidance, and security notes.

## Create a public repository

Run the launcher with the switch:

```cmd
Run-GitHub-Uploader.cmd -PublicRepo
```

Or invoke PowerShell directly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".github-uploader\Upload-To-GitHub.ps1" -ProjectPath "." -PublicRepo
```

The switch affects only a repository newly created by the uploader. Existing repository visibility is left unchanged. Without the switch, new repositories are private.

## Requirements

- Windows 10/11
- Windows PowerShell 5.1
- Git for Windows
- GitHub token with permissions for repository contents, Actions artifacts, and repository creation as applicable

See `README.md` for installation, setup, token permissions, and security notes.
