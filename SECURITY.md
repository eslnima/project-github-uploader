# Security policy

## Reporting a vulnerability

Please do not report security vulnerabilities in public issues. Contact the repository maintainer privately through the contact method listed on the GitHub profile or repository page.

Do not include personal access tokens, credential files, private repository data, or other secrets in reports.

## Token safety

Use a least-privilege GitHub token, keep Windows and Git for Windows up to date, and revoke the token promptly if it may have been exposed. The utility stores the token encrypted with Windows DPAPI outside the project directory, but the token is available to the running process while the utility operates.
