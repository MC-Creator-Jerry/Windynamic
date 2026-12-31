#requires -Version 5.1
# Syntax lint for all .ps1 files (no window, no sound).

$root = Split-Path -Parent $PSScriptRoot
$bad = 0
Get-ChildItem -Path $root -Recurse -Filter *.ps1 | ForEach-Object {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$errors)
    if ($errors -and $errors.Count -gt 0) {
        $bad++
        Write-Host ("[SYNTAX] " + $_.FullName)
        $errors | Select-Object -First 10 | ForEach-Object {
            Write-Host ("   line " + $_.Extent.StartLineNumber + ": " + $_.Message)
        }
    }
}
if ($bad -eq 0) { Write-Host 'LINT OK' }
exit $bad
