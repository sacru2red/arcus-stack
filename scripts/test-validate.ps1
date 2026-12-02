# Regression tests for scripts/validate.ps1: each case copies the tracked repo to a temp dir,
# injects one defect, and asserts the validator's exit code.
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$Shell = (Get-Process -Id $PID).Path
$Failed = 0

# A just-exited child shell or a virus scanner can hold a file in the copy for a moment; retry, then warn.
function Remove-TempTree([string]$Path) {
    for ($Try = 1; $Try -le 10; $Try++) {
        try { Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop; return } catch { Start-Sleep -Milliseconds 300 }
    }
    Write-Warning "Could not remove temp folder $Path"
}

function New-RepoCopy {
    $Dir = Join-Path ([IO.Path]::GetTempPath()) ("arcus-validate-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $Dir | Out-Null
    Push-Location $RepoRoot
    try {
        foreach ($Rel in (git ls-files)) {
            $Dest = Join-Path $Dir $Rel
            New-Item -ItemType Directory -Path (Split-Path -Parent $Dest) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $RepoRoot $Rel) -Destination $Dest
        }
        foreach ($Rel in (git ls-files --others --exclude-standard)) {
            $Dest = Join-Path $Dir $Rel
            New-Item -ItemType Directory -Path (Split-Path -Parent $Dest) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $RepoRoot $Rel) -Destination $Dest
        }
    } finally {
        Pop-Location
    }
    return $Dir
}

# $Tag, when given, must appear in the validator output, so a case proves which check caught the defect.
function Test-Case([string]$Name, [int]$ExpectedExit, [scriptblock]$Mutate, [string]$Tag = "") {
    $Dir = New-RepoCopy
    try {
        & $Mutate $Dir
        # Windows PowerShell 5.1 turns redirected native stderr into a terminating error under "Stop".
        $ErrorActionPreference = "Continue"
        $Output = (& $Shell -NoProfile -File (Join-Path $Dir "scripts\validate.ps1") *>&1 | Out-String)
        $Actual = $LASTEXITCODE
        $ErrorActionPreference = "Stop"
        $TagSeen = ($Tag -eq "") -or $Output.Contains($Tag)
        if ($Actual -eq $ExpectedExit -and $TagSeen) {
            Write-Host "[PASS] $Name (exit $Actual)"
        } elseif (-not $TagSeen) {
            Write-Host "[FAIL] $Name (exit $Actual, but no '$Tag' failure in the output)" -ForegroundColor Red
            $script:Failed++
        } else {
            Write-Host "[FAIL] $Name (expected exit $ExpectedExit, got $Actual)" -ForegroundColor Red
            $script:Failed++
        }
    } finally {
        Remove-TempTree $Dir
    }
}

Test-Case "clean copy passes" 0 { param($d) }

Test-Case "broken backtick-labelled link fails" 1 {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-plan\SKILL.md") -Value "`nSee [``missing``](../arcus-nope/SKILL.md)."
}

Test-Case "stray non-arcus skill folder fails" 1 {
    param($d)
    New-Item -ItemType Directory -Path (Join-Path $d "skills\stray") | Out-Null
}

Test-Case "non-arcus skill folder with a matching SKILL.md fails the namespace check" 1 {
    param($d)
    $Old = Join-Path (Join-Path $d "skills") "arcus-why"
    $File = Join-Path $Old "SKILL.md"
    (Get-Content -LiteralPath $File -Raw) -replace '(?m)^name:\s*arcus-why', 'name: why' | Set-Content -LiteralPath $File -NoNewline
    Rename-Item -LiteralPath $Old -NewName "why"
}

Test-Case "tool state folder skills/.omc is ignored" 0 {
    param($d)
    New-Item -ItemType Directory -Path (Join-Path $d "skills\.omc\state") -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $d "skills\.omc\state\notes.md") -Value "---`nfoo: bar`n---`n[x](./nope.md)"
}

Test-Case "invalid plugin manifest JSON fails" 1 {
    param($d)
    Set-Content -LiteralPath (Join-Path $d ".claude-plugin\plugin.json") -Value "{ not json"
}

Test-Case "frontmatter name mismatch fails" 1 {
    param($d)
    $File = Join-Path $d "skills\arcus-why\SKILL.md"
    (Get-Content -LiteralPath $File -Raw) -replace '(?m)^name:\s*arcus-why', 'name: arcus-whyy' | Set-Content -LiteralPath $File -NoNewline
}

Test-Case "NOTICE entry for a missing file fails" 1 -Tag "[License] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "NOTICE") -Value "  - skills/arcus-mode/internal/does-not-exist.md"
}

Test-Case "license text referenced by NOTICE but missing fails" 1 -Tag "[License] " {
    param($d)
    Remove-Item -LiteralPath (Join-Path (Join-Path $d "LICENSES") "yoonmoon-MIT.txt")
}

Test-Case "bare backslash LICENSES reference to a missing file fails" 1 -Tag "[License] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "NOTICE") -Value "See LICENSES\missing-MIT.txt for details."
}

Test-Case "LICENSES reference followed by a period still fails when missing" 1 -Tag "[License] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "NOTICE") -Value "See LICENSES/a."
}

Test-Case "./LICENSES reference to a missing file fails" 1 -Tag "[License] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "NOTICE") -Value "See ./LICENSES/missing-MIT.txt"
}

# Each line pins one guard of the license-reference regex: dropping that guard makes the
# reference resolve to a non-existent path (or a skipped one get checked), so the case exits 1.
Test-Case "wrapped, punctuated, fragment, URL and THIRD-PARTY LICENSES mentions resolve or are skipped" 0 {
    param($d)
    $Lines = @(
        'Double quotes: "LICENSES/pstack-MIT.txt"is',
        'Single quotes: ''LICENSES/pstack-MIT.txt''s',
        'Backticks: `LICENSES/Apache-2.0.txt`x',
        'Angle brackets: <LICENSES/pstack-MIT.txt>x',
        'Reference link: [LICENSES/pstack-MIT.txt][1]',
        'Tight emphasis: *LICENSES/pstack-MIT.txt*x',
        'Square brackets: [LICENSES/pstack-MIT.txt]',
        'Emphasis: *LICENSES/pstack-MIT.txt*',
        'Period: LICENSES/pstack-MIT.txt.',
        'Comma: LICENSES/pstack-MIT.txt, then text',
        'Exclamation: LICENSES/pstack-MIT.txt!',
        'Question: LICENSES/pstack-MIT.txt?',
        'Dot slash: ./LICENSES/pstack-MIT.txt',
        'Fragment: LICENSES/Apache-2.0.txt#L1',
        'URL path: https://example.com/LICENSES/none.txt',
        'Query value: https://example.com/?f=LICENSES/none.txt',
        'Query start: https://example.com/a?LICENSES/none.txt',
        'Query join: https://example.com/a?x=1&LICENSES/none.txt',
        'Dotted name: see.LICENSES/none.txt',
        'Other tool: THIRD-PARTY-LICENSES/none.txt'
    )
    Add-Content -LiteralPath (Join-Path $d "NOTICE") -Value $Lines
    & $Shell -NoProfile -File (Join-Path $d "scripts\sync-notices.ps1") *> $null
}

function Add-PstackEntry([string]$Dir, [string]$Entry) {
    $File = Join-Path $Dir "NOTICE"
    $Text = [IO.File]::ReadAllText($File)
    [IO.File]::WriteAllText($File, $Text.Replace("  - skills/arcus-why/SKILL.md`n", "  - skills/arcus-why/SKILL.md`n$Entry`n"))
}

Test-Case "NOTICE entry for an existing file without a regenerated skill notice fails" 1 -Tag "[Notices] " {
    param($d)
    Add-PstackEntry $d "  - skills/arcus-plan/SKILL.md"
}

Test-Case "NOTICE entry for an existing file passes once sync-notices.ps1 regenerates" 0 {
    param($d)
    Add-PstackEntry $d "  - skills/arcus-plan/SKILL.md"
    & $Shell -NoProfile -File (Join-Path $d "scripts\sync-notices.ps1") *> $null
}

Test-Case "orphaned skill notice for a skill without NOTICE entries fails" 1 -Tag "[Notices] " {
    param($d)
    Set-Content -LiteralPath (Join-Path $d "skills\arcus-plan\THIRD_PARTY_NOTICES.md") -Value "# stale"
}

Test-Case "deleted skill notice fails" 1 -Tag "[Notices] " {
    param($d)
    Remove-Item -LiteralPath (Join-Path $d "skills\arcus-why\THIRD_PARTY_NOTICES.md")
}

Test-Case "hand-edited skill notice fails" 1 -Tag "[Notices] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-why\THIRD_PARTY_NOTICES.md") -Value "extra"
}

Test-Case "sibling skill link without a co-install guard fails" 1 -Tag "[Co-install Guard] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-mode\SKILL.md") -Value "`n- Reviews go to [``arcus-review``](../arcus-review/SKILL.md)."
}

Test-Case "guard on the second of two sibling links does not cover the first" 1 -Tag "[Co-install Guard] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-mode\SKILL.md") -Value "`nSee [a](../arcus-review/SKILL.md) and [b](../arcus-plan/SKILL.md) *(when co-installed)*."
}

Test-Case "guarded sibling skill link passes" 0 {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-mode\SKILL.md") -Value "`n- Reviews go to [``arcus-review``](../arcus-review/SKILL.md) *(when co-installed)*."
}

Test-Case "unguarded cross-skill link in an internal file fails" 1 -Tag "[Co-install Guard] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-mode\internal\checklist.md") -Value "`nSee [arcus-why](../../arcus-why/SKILL.md)."
}

Test-Case "link inside the same skill needs no guard" 0 {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-mode\internal\checklist.md") -Value "`nSee [arcus-mode](../SKILL.md) and [worker](../../arcus-mode/worker.md)."
}

Test-Case "drifted security scope in a folded description fails" 1 -Tag "[Security Scope] " {
    param($d)
    $File = Join-Path $d "skills\arcus-security\SKILL.md"
    (Get-Content -LiteralPath $File -Raw) -replace 'SSRF or outbound URLs, deserialization, CI workflows, or dependency', 'CI workflows, or dependency' | Set-Content -LiteralPath $File -NoNewline
}

Test-Case "drifted security list without the authn anchor fails" 1 -Tag "[Security Scope] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-plan\SKILL.md") -Value "`n- For billing, PII, or untrusted input sinks, run arcus-security."
}

Test-Case "drifted security trigger list fails" 1 -Tag "[Security Scope] " {
    param($d)
    Add-Content -LiteralPath (Join-Path $d "skills\arcus-work-loop\SKILL.md") -Value "`n- When edits touch authn/authz, billing, CI workflows, or dependency manifests, run arcus-security."
}

if ($Failed -gt 0) {
    Write-Host "`n$Failed validate.ps1 regression case(s) failed." -ForegroundColor Red
    exit 1
}
Write-Host "`nAll validate.ps1 regression cases passed."
exit 0
