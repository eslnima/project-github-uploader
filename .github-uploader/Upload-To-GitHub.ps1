[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ProjectPath,
    [switch]$PublicRepo
)

$ErrorActionPreference = 'Stop'
$ProjectPath = (Resolve-Path -LiteralPath $ProjectPath).Path
$ToolDir = $PSScriptRoot
$UserFile = Join-Path $ToolDir 'github-username.txt'
$RepoFile = Join-Path $ToolDir 'github-repository.txt'
$CredentialRoot = Join-Path $env:LOCALAPPDATA 'ProjectGitHubUploader'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Read-NonEmpty([string]$Prompt) {
    do {
        $value = (Read-Host $Prompt).Trim()
        if ([string]::IsNullOrWhiteSpace($value)) { Write-Host 'Please enter a value.' -ForegroundColor Yellow }
    } while ([string]::IsNullOrWhiteSpace($value))
    return $value
}
function Get-CredentialFile([string]$Login) {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Login.ToLowerInvariant())
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
    return (Join-Path $CredentialRoot ($hash + '.token'))
}
function Save-Token([string]$Login, [Security.SecureString]$Secret) {
    New-Item -ItemType Directory -Force -Path $CredentialRoot | Out-Null
    $encrypted = ConvertFrom-SecureString -SecureString $Secret
    [IO.File]::WriteAllText((Get-CredentialFile $Login), $encrypted, $Utf8NoBom)
}
function Load-Token([string]$Login) {
    $path = Get-CredentialFile $Login
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try { return (ConvertTo-SecureString -String ([IO.File]::ReadAllText($path))) }
    catch { return $null }
}
function Convert-SecureStringToPlainText([Security.SecureString]$Secret) {
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secret)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}
function Invoke-GitHub([string]$Method, [string]$Uri, [string]$Token, $Body = $null) {
    $headers = @{
        Authorization = "Bearer $Token"
        Accept = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
        'User-Agent' = 'Project-GitHub-Uploader'
    }
    $params = @{ Method=$Method; Uri=$Uri; Headers=$headers; ErrorAction='Stop' }
    if ($null -ne $Body) {
        $params.ContentType = 'application/json'
        $params.Body = ($Body | ConvertTo-Json -Depth 10)
    }
    return Invoke-RestMethod @params
}
function Test-GitHubRepo([string]$Login, [string]$Repo, [string]$Token) {
    try { return (Invoke-GitHub GET "https://api.github.com/repos/$Login/$Repo" $Token) }
    catch {
        $status = 0
        if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
        if ($status -eq 404) { return $null }
        throw
    }
}

try {
    Write-Host ''
    Write-Host 'GitHub project uploader' -ForegroundColor Cyan
    Write-Host "Project folder: $ProjectPath"
    Write-Host ''

    if (-not (Get-Command git.exe -ErrorAction SilentlyContinue)) {
        throw 'Git was not found. Install Git for Windows (https://git-scm.com/download/win), then run this script again.'
    }

    if (Test-Path -LiteralPath $UserFile) {
        $login = ([IO.File]::ReadAllText($UserFile)).Trim()
        Write-Host "Saved GitHub username: $login"
        $change = Read-Host 'Use this username? [Y/n]'
        if ($change -match '^(n|no)$') { $login = Read-NonEmpty 'GitHub username' }
    } else { $login = Read-NonEmpty 'GitHub username' }

    $secureToken = Load-Token $login
    if ($null -eq $secureToken) {
        Write-Host 'A token is needed for this GitHub account.'
        $secureToken = Read-Host 'GitHub personal access token (input is hidden)' -AsSecureString
    }

    $token = Convert-SecureStringToPlainText $secureToken
    try {
        $me = Invoke-GitHub GET 'https://api.github.com/user' $token
        if ($me.login -ne $login) { throw "The token belongs to '$($me.login)', not '$login'. Use the matching username." }
        Save-Token $login $secureToken
        [IO.File]::WriteAllText($UserFile, $login, $Utf8NoBom)
        Write-Host "Authenticated as $($me.login)." -ForegroundColor Green

        if (Test-Path -LiteralPath $RepoFile) {
            $repo = ([IO.File]::ReadAllText($RepoFile)).Trim()
            Write-Host "Saved repository name: $repo"
            $changeRepo = Read-Host 'Use this repository? [Y/n]'
            if ($changeRepo -match '^(n|no)$') { $repo = Read-NonEmpty 'Repository name (without URL)' }
        } else { $repo = Read-NonEmpty 'Repository name (without URL)' }

        $repo = $repo.Trim()
        if ($repo -notmatch '^[A-Za-z0-9._-]+$') {
            throw 'Repository names may contain only letters, numbers, dots, underscores, and hyphens.'
        }

        $remoteRepo = Test-GitHubRepo $login $repo $token
        if ($null -eq $remoteRepo) {
            $makePrivate = -not $PublicRepo.IsPresent
            if ($makePrivate) {
                Write-Host "Repository '$repo' does not exist. Creating it as a PRIVATE repository..."
            } else {
                Write-Host "Repository '$repo' does not exist. Creating it as a PUBLIC repository..." -ForegroundColor Yellow
            }
            $remoteRepo = Invoke-GitHub POST 'https://api.github.com/user/repos' $token @{
                name = $repo; private = $makePrivate; auto_init = $false
                description = 'Uploaded with Project GitHub Uploader'
            }
            $visibilityLabel = if ($makePrivate) { 'private' } else { 'public' }
            Write-Host "Repository created ($visibilityLabel)." -ForegroundColor Green
        } else {
            Write-Host 'Repository exists. Its visibility will not be changed.' -ForegroundColor Green
        }
        [IO.File]::WriteAllText($RepoFile, $repo, $Utf8NoBom)

        Push-Location $ProjectPath
        try {
            # Windows PowerShell 5.1 may treat native Git stderr as a terminating
            # PowerShell error under ErrorActionPreference=Stop. Git commands below
            # are checked explicitly through LASTEXITCODE instead.
            $savedEap = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try {
                $insideGit = (& git rev-parse --is-inside-work-tree 2>$null)
                $probeCode = $LASTEXITCODE
                if ($probeCode -ne 0 -or $insideGit -ne 'true') {
                    & git init
                    if ($LASTEXITCODE -ne 0) { throw 'git init failed.' }
                }

                $expectedUrl = "https://github.com/$login/$repo.git"
                $origin = (& git remote get-url origin 2>$null)
                $remoteCode = $LASTEXITCODE
                if ($remoteCode -eq 0 -and $origin) {
                    $normalizedOrigin = $origin.Trim().TrimEnd('/')
                    $normalizedExpected = $expectedUrl.TrimEnd('/')
                    if ($normalizedOrigin -notmatch [regex]::Escape($normalizedExpected) + '$') {
                        $answer = Read-Host "Existing origin is '$origin'. Replace it with '$expectedUrl'? [y/N]"
                        if ($answer -notmatch '^(y|yes)$') { throw 'Stopped to avoid changing your existing Git remote.' }
                        & git remote set-url origin $expectedUrl
                        if ($LASTEXITCODE -ne 0) { throw 'Could not update origin remote.' }
                    }
                } else {
                    & git remote add origin $expectedUrl
                    if ($LASTEXITCODE -ne 0) { throw 'Could not add origin remote.' }
                }

                & git config user.name $login
                if ($LASTEXITCODE -ne 0) { throw 'Could not set Git user.name.' }
                & git config user.email "$($me.id)+$login@users.noreply.github.com"
                if ($LASTEXITCODE -ne 0) { throw 'Could not set Git user.email.' }

                # Keep downloaded Actions artifacts local; they already live in GitHub Actions.
                # Add the ignore rule and untrack any copies that may have been committed before.
                $gitIgnorePath = Join-Path $ProjectPath '.gitignore'
                $artifactIgnoreRule = '/github-action-artifacts/'
                if (-not (Test-Path -LiteralPath $gitIgnorePath)) {
                    [IO.File]::WriteAllText($gitIgnorePath, $artifactIgnoreRule + [Environment]::NewLine, $Utf8NoBom)
                } else {
                    $ignoreLines = [IO.File]::ReadAllLines($gitIgnorePath)
                    if ($ignoreLines -notcontains $artifactIgnoreRule) {
                        [IO.File]::AppendAllText($gitIgnorePath, [Environment]::NewLine + $artifactIgnoreRule + [Environment]::NewLine, $Utf8NoBom)
                    }
                }
                & git rm -r --cached --ignore-unmatch -- github-action-artifacts
                if ($LASTEXITCODE -ne 0) { throw 'Could not exclude previously tracked GitHub Actions artifacts.' }

                & git add -A
                if ($LASTEXITCODE -ne 0) { throw 'git add failed.' }

                & git diff --cached --quiet
                $diffCode = $LASTEXITCODE
                $uploadedChanges = $false
                if ($diffCode -eq 1) {
                    $message = "Update $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
                    & git commit -m $message
                    if ($LASTEXITCODE -ne 0) { throw 'git commit failed. Check your Git configuration and repository status.' }
                    $uploadedChanges = $true
                } elseif ($diffCode -eq 0) {
                    Write-Host 'No new or changed files to commit.'
                } else { throw 'Could not inspect staged changes.' }

                # Use a temporary Authorization header via process environment-backed
                # Git config. This bypasses askpass/GCM without storing the token in Git config.
                $basicBytes = [Text.Encoding]::UTF8.GetBytes("$login`:$token")
                $basicAuth = [Convert]::ToBase64String($basicBytes)
                $gitConfigEnvNames = @('GIT_CONFIG_COUNT','GIT_CONFIG_KEY_0','GIT_CONFIG_VALUE_0','GIT_TERMINAL_PROMPT','GCM_INTERACTIVE','GIT_ASKPASS')
                $oldGitConfigEnv = @{}
                foreach ($name in $gitConfigEnvNames) {
                    $oldGitConfigEnv[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
                }
                try {
                    $env:GIT_CONFIG_COUNT = '1'
                    $env:GIT_CONFIG_KEY_0 = 'http.extraheader'
                    $env:GIT_CONFIG_VALUE_0 = "AUTHORIZATION: basic $basicAuth"
                    $env:GIT_TERMINAL_PROMPT = '0'
                    $env:GCM_INTERACTIVE = 'never'
                    Remove-Item Env:\GIT_ASKPASS -ErrorAction SilentlyContinue
                    & git -c credential.helper= -c credential.interactive=never push -u origin HEAD
                    if ($LASTEXITCODE -ne 0) {
                        throw 'git push failed. The token may lack repository Contents read/write permission, or the remote branch may have rejected the push.'
                    }
                } finally {
                    foreach ($name in $gitConfigEnvNames) {
                        $oldValue = $oldGitConfigEnv[$name]
                        if ($null -eq $oldValue) {
                            Remove-Item ("Env:\" + $name) -ErrorAction SilentlyContinue
                        } else {
                            [Environment]::SetEnvironmentVariable($name, $oldValue, 'Process')
                        }
                    }
                    $basicAuth = $null
                    $basicBytes = $null
                }
                Write-Host 'Project pushed to GitHub.' -ForegroundColor Green
                if ($uploadedChanges) {
                    Write-Host ''
                    Write-Host 'New or changed files were uploaded. Waiting 5 minutes for GitHub Actions to build the artifacts...'
                    Start-Sleep -Seconds 300
                }
            } finally {
                $ErrorActionPreference = $savedEap
            }
        } finally { Pop-Location }

        Write-Host ''
        Write-Host 'Checking for GitHub Actions artifacts...'
        $artifactResponse = Invoke-GitHub GET "https://api.github.com/repos/$login/$repo/actions/artifacts?per_page=100" $token
        $availableArtifacts = @($artifactResponse.artifacts | Where-Object { -not $_.expired -and $_.size_in_bytes -gt 0 })

        # Artifact names carry the build version. A downloaded ZIP is stored as
        # <artifact-name>-<GitHub-artifact-id>.zip, so match the complete name
        # (not a partial/prefix match) and ignore the changing artifact ID.
        $downloadDir = Join-Path $ProjectPath 'github-action-artifacts'
        $localArtifactFiles = @()
        if (Test-Path -LiteralPath $downloadDir -PathType Container) {
            $localArtifactFiles = @(Get-ChildItem -LiteralPath $downloadDir -File -Filter '*.zip' -ErrorAction Stop)
        }
        $artifacts = @()
        $alreadyDownloaded = @()
        foreach ($artifact in $availableArtifacts) {
            $namePattern = '^' + [regex]::Escape([string]$artifact.name) + '-\d+\.zip$'
            $existsLocally = $false
            foreach ($localFile in $localArtifactFiles) {
                if ($localFile.Name -match $namePattern) { $existsLocally = $true; break }
            }
            if ($existsLocally) { $alreadyDownloaded += $artifact }
            else { $artifacts += $artifact }
        }
        if ($alreadyDownloaded.Count -gt 0) {
            Write-Host ''
            Write-Host 'Skipping artifacts already downloaded locally (same exact artifact name/build version):' -ForegroundColor DarkGray
            foreach ($artifact in $alreadyDownloaded) { Write-Host "  - $($artifact.name)" -ForegroundColor DarkGray }
        }

        if ($artifacts.Count -eq 0) {
            if ($availableArtifacts.Count -eq 0) { Write-Host 'No downloadable, unexpired Actions artifacts were found.' }
            else { Write-Host 'All available artifact build versions are already downloaded.' -ForegroundColor Green }
        } else {
            Write-Host ''
            Write-Host 'Available artifacts:'
            for ($i = 0; $i -lt $artifacts.Count; $i++) {
                $a = $artifacts[$i]
                $sizeMB = [math]::Round($a.size_in_bytes / 1MB, 1)
                Write-Host ("[{0}] {1} | workflow run #{2} | {3} MB" -f ($i+1), $a.name, $a.workflow_run.id, $sizeMB)
            }
            $selection = Read-Host 'Enter artifact number to download, A for all, or press Enter to skip'
            $chosen = @()
            if ($selection -match '^(a|all)$') { $chosen = $artifacts }
            elseif ($selection -match '^\d+$' -and [int]$selection -ge 1 -and [int]$selection -le $artifacts.Count) {
                $chosen = @($artifacts[[int]$selection - 1])
            } elseif ($selection -ne '') { Write-Host 'Invalid selection; skipping artifact downloads.' -ForegroundColor Yellow }

            if ($chosen.Count -gt 0) {
                $downloadDir = Join-Path $ProjectPath 'github-action-artifacts'
                New-Item -ItemType Directory -Force -Path $downloadDir | Out-Null
                foreach ($artifact in $chosen) {
                    $zipPath = Join-Path $downloadDir ($artifact.name + '-' + $artifact.id + '.zip')
                    $downloadUrl = "https://api.github.com/repos/$login/$repo/actions/artifacts/$($artifact.id)/zip"
                    Invoke-WebRequest -Uri $downloadUrl -Headers @{
                        Authorization = "Bearer $token"
                        Accept = 'application/vnd.github+json'
                        'X-GitHub-Api-Version' = '2022-11-28'
                        'User-Agent' = 'Project-GitHub-Uploader'
                    } -OutFile $zipPath -ErrorAction Stop
                    Write-Host "Downloaded: $zipPath" -ForegroundColor Green
                }
            }
        }
    } finally { $token = $null }
} catch {
    Write-Host ''
    Write-Host ("ERROR: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
