# Uploader files

This folder contains the PowerShell uploader and its Windows launcher.

- `Run-GitHub-Uploader.cmd` launches the uploader for the parent project folder and forwards command-line options such as `-PublicRepo`.
- `Upload-To-GitHub.ps1` contains the uploader implementation. Its `-PublicRepo` switch applies only when creating a repository that does not already exist.

See the repository root `README.md` for installation, token permissions, security details, and examples.

The uploader creates `github-username.txt` and `github-repository.txt` here to remember the selected account and repository. These local configuration files must not be committed.
