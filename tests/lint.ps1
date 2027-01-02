#requires -Version 5.1
# Syntax + encoding lint for all .ps1 files (no window, no sound).
# PowerShell 5.1 requires UTF-8 BOM for Chinese literals; CRLF keeps diffs stable.

$root = Split-Path -Parent $PSScriptRoot
$bad = 0
$count = 0
$bom = [byte[]](0xEF, 0xBB, 0xBF)
Get-ChildItem -Path $root -Recurse -Filter *.ps1 | ForEach-Object {
    $count++
    $bytes = [System.IO.File]::ReadAllBytes($_.FullName)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq $bom[0] -and $bytes[1] -eq $bom[1] -and $bytes[2] -eq $bom[2])
    $text = [System.Text.Encoding]::UTF8.GetString($bytes, $(if ($hasBom) { 3 } else { 0 }), $bytes.Length - $(if ($hasBom) { 3 } else { 0 }))
    if (-not $hasBom -or $text -match '(?<!\r)\n') {
        $bad++
        Write-Host ("[ENCODING] " + $_.FullName + " (BOM=" + $hasBom + ")")
    }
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
if ($bad -eq 0) { Write-Host ("LINT OK (" + $count + " files)") }
exit $bad
