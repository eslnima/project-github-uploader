# Changelog

## v6.0.0 — Public release

- Prepared the V6 uploader as a public, documented project.
- Added the `-PublicRepo` command-line switch to create new repositories as public when explicitly requested.
- Kept private repository creation as the default.
- Ensured existing repositories are not changed to public or private by the visibility switch.
- Updated both Windows launchers to forward command-line options to PowerShell.
- Documented artifact duplicate detection by exact GitHub Actions artifact name/build version.
