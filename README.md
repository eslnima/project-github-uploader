# Project GitHub Uploader

A small Windows utility for publishing a local project folder to GitHub and retrieving build artifacts created by GitHub Actions.

![Windows PowerShell usage example](docs/screenshots/command-example.png)

![Exact build-version artifact detection example](docs/screenshots/artifact-detection.png)

## Highlights

- Initializes Git in the project folder when needed, then commits and pushes changes.
- Creates a GitHub repository by name when it does not already exist.
- **Private repositories are the default.** Pass `-PublicRepo` to create a new public repository instead.
- Never changes the visibility of an existing repository.
- Prompts before replacing a different existing `origin` remote.
- Waits five minutes after a push, then checks for GitHub Actions artifacts.
- Downloads one selected artifact or all available artifacts.
- Skips an artifact when the exact same artifact name/build version is already downloaded locally.
- Keeps downloaded Actions artifacts out of Git uploads.
- Stores the GitHub token encrypted with Windows DPAPI outside the project folder.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1
- Git for Windows installed and available on `PATH`
- A GitHub personal access token with permissions for the operations you intend to use

## Quick start

### Upload this repository

1. Download and extract this project, or clone it.
2. Double-click `Run-GitHub-Uploader.cmd`.
3. Enter your GitHub username, repository name, and token when prompted.
4. Review the prompts and confirm the upload.

### Install the uploader in another project

1. Download or clone this repository.
2. Copy the `.github-uploader` folder into the root of the project you want to upload.
3. Run `.github-uploader\Run-GitHub-Uploader.cmd`.

The launcher automatically targets the parent folder of `.github-uploader` as the project folder.

## Repository visibility options

New repositories are **private by default**. To create a new public repository, pass the `-PublicRepo` switch.

| How you launch it | Command |
|---|---|
| Root launcher | `Run-GitHub-Uploader.cmd -PublicRepo` |
| Installed project launcher | `.github-uploader\Run-GitHub-Uploader.cmd -PublicRepo` |
| Direct PowerShell | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".github-uploader\Upload-To-GitHub.ps1" -ProjectPath "." -PublicRepo` |

For a private repository, omit `-PublicRepo`:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".github-uploader\Upload-To-GitHub.ps1" -ProjectPath "."
```

**Important:** `-PublicRepo` controls the visibility only when the script creates a repository that does not already exist. If the named repository already exists, the uploader leaves its visibility unchanged. The GitHub token must have permission to create repositories with the requested visibility; organization policies may restrict public repository creation.

## GitHub token permissions

Use a token that can access the destination repository and perform the operations you need:

- Repository contents: read and write, for pushing commits.
- Actions: read, for listing and downloading workflow artifacts.
- Repository creation permission, if the utility needs to create a repository.

For a classic personal access token, `repo` is generally needed for private repositories. Fine-grained token permissions and organization policies differ; check GitHub's current token documentation when creating a token. Never paste a token into an issue, commit, screenshot, or public file.

## Token storage and security

- The token is entered using hidden input and saved encrypted with Windows DPAPI.
- The encrypted token is stored under `%LOCALAPPDATA%\ProjectGitHubUploader`, outside the project folder.
- DPAPI protection is tied to the Windows user context; the saved token is not intended to be portable to another Windows account or computer.
- During a push, temporary process-scoped Git configuration supplies authentication. The token is not added to the remote URL or persistent Git configuration.
- The token is available to the running PowerShell process while API requests and Git authentication are performed. Use a least-privilege token and revoke it if you suspect exposure.

## GitHub Actions artifact detection

The GitHub Actions artifact name is treated as the build-version identifier. A downloaded artifact is stored as:

```text
github-action-artifacts/<artifact-name>-<github-artifact-id>.zip
```

When checking available artifacts, the uploader compares the complete artifact name and expects the numeric GitHub artifact ID suffix. The artifact ID itself is not used as the build-version comparison, because it can change between workflow runs. If a local ZIP for that exact artifact name exists, that build is skipped; different artifact names remain available.

Keep the build version in your workflow's artifact name so exact-version detection continues to work.

## Important behavior and limitations

- The uploader adds `/github-action-artifacts/` to the project root `.gitignore` and removes that folder from Git tracking if it was tracked previously. Local files are not deleted.
- Review `.gitignore` before uploading. Do not commit `.env` files, credentials, API keys, private data, or generated files you do not intend to publish.
- The tool does not force-push. If the remote branch contains unrelated commits and Git rejects the push, resolve the Git history manually.
- Actions artifacts must be unexpired and accessible to the supplied token.
- The five-minute wait is a fixed delay, not a guarantee that a workflow has completed. If no artifact is ready, run the uploader again later.
- This utility currently targets Windows PowerShell 5.1 and Git for Windows.

## License

MIT. See [LICENSE](LICENSE).

## Support and contributions

Please include your Windows version, PowerShell version, relevant non-sensitive error text, and reproduction steps when reporting a problem. Never include access tokens, private repository URLs, or other secrets. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).
