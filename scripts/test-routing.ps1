# Routing check for arcus-mode: does an organic "/arcus-mode <request>" make the agent open the skill files its triggers name?
# Each case gets a fresh throwaway git project with the skills under test copied into .claude/skills and .agents/skills.
#
#   -Agent claude          runs `claude -p` per case and grades its stream-json transcript. Only Read calls on files under
#                          the throwaway project, Skill calls, and subagent prompts that name such files count, and
#                          --setting-sources project,local keeps user-level skills (a stale global install) out of the run.
#                          The agent may edit files and run git, node and npm inside the project, so it reaches later
#                          pipeline steps. Each case is capped by -MaxTurns and -MaxBudgetUsd; six cases cost real money.
#   -Agent none -TranscriptDir <dir>
#                          grades transcripts captured from another agent (codex, cursor, opencode, agy), one
#                          <case-id>.txt per case. This mode only matches skill paths anywhere in the text, so prose that
#                          names a file counts as opening it. It is a weaker check than the claude mode. A <case-id>.jsonl
#                          saved by the claude mode is regraded with the strict parser instead.
#   -SkillsRoot <dir>      grades another skills folder, for example one from a main worktree, as a baseline.
param(
    [ValidateSet("claude", "none")] [string]$Agent = "claude",
    [string]$TranscriptDir = "",
    [string[]]$Case = @(),
    [int]$MaxTurns = 30,
    [double]$MaxBudgetUsd = 2.5,
    [string]$Model = "",
    [string]$SkillsRoot = ""
)
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
if ($SkillsRoot -eq "") { $SkillsRoot = Join-Path $RepoRoot "skills" }
$Spec = Get-Content -LiteralPath (Join-Path $PSScriptRoot "routing-cases.json") -Raw | ConvertFrom-Json
$Cases = @($Spec.cases | Where-Object { $Case.Count -eq 0 -or $Case -contains $_.id })
if ($Cases.Count -eq 0) { throw "No routing case matches -Case '$($Case -join ', ')'." }
if ($Agent -eq "none" -and $TranscriptDir -eq "") { throw "Pass -TranscriptDir when -Agent is none." }

function Write-Seed([string]$Dir, $Files) {
    foreach ($Prop in $Files.PSObject.Properties) {
        $Dest = Join-Path $Dir $Prop.Name
        New-Item -ItemType Directory -Path (Split-Path -Parent $Dest) -Force | Out-Null
        [IO.File]::WriteAllText($Dest, $Prop.Value)
    }
}

function New-Project($C, [string]$Dir) {
    New-Item -ItemType Directory -Path $Dir | Out-Null
    Write-Seed $Dir $Spec.seed
    foreach ($Sub in @((Join-Path ".claude" "skills"), (Join-Path ".agents" "skills"))) {
        $Target = Join-Path $Dir $Sub
        New-Item -ItemType Directory -Path $Target -Force | Out-Null
        Copy-Item -Path (Join-Path $SkillsRoot "arcus-*") -Destination $Target -Recurse
    }
    Push-Location $Dir
    try {
        git init -q; git -c core.autocrlf=false add -A; git -c user.name=dev -c user.email=dev@example.invalid commit -qm "init"
    } finally { Pop-Location }
    if ($C.dirty) { Write-Seed $Dir $C.dirty }
}

function Add-SkillPath($Set, [string]$Path, [string]$RootFwd) {
    $P = $Path.Replace([char]92, [char]47)
    if ($P -match '^/([A-Za-z])/') { $P = $Matches[1] + ':/' + $P.Substring(3) }
    if ($P.StartsWith($RootFwd, [StringComparison]::OrdinalIgnoreCase) -and $P -match '/skills/(arcus-[^/]+/.+\.md)$') { [void]$Set.Add($Matches[1]) }
}

function Get-OpenedFromStreamJson([string]$Text, [string]$Root) {
    $RootFwd = $Root.Replace([char]92, [char]47).TrimEnd([char]47) + '/'
    $Opened = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($Line in ($Text -split "`n")) {
        if (-not $Line.Trim().StartsWith("{")) { continue }
        try { $Evt = $Line | ConvertFrom-Json } catch { continue }
        if ($Evt.type -ne "assistant") { continue }
        foreach ($Part in @($Evt.message.content)) {
            if ($Part.type -ne "tool_use") { continue }
            if ($Part.name -eq "Read" -and $Part.input.file_path) {
                Add-SkillPath $Opened $Part.input.file_path $RootFwd
            } elseif ($Part.name -eq "Skill" -and $Part.input.skill -match '^(arcus-[a-z-]+)$') {
                [void]$Opened.Add("$($Matches[1])/SKILL.md")
            } elseif ($Part.name -eq "Agent" -and $Part.input.prompt) {
                foreach ($M in [regex]::Matches($Part.input.prompt, '[A-Za-z]:[\\/][^\s`"''<>|]+?\.md')) { Add-SkillPath $Opened $M.Value $RootFwd }
            } elseif ($Part.name -in @("Bash", "PowerShell") -and $Part.input.command) {
                # A shell read (cat, Get-Content, head) of the project's own skill copy, by relative or absolute path.
                $Cmd = $Part.input.command.Replace([char]92, [char]47)
                # Relative tokens count (the shell runs inside the project); absolute ones only under the project root.
                foreach ($M in [regex]::Matches($Cmd, '([^\s"''|;&<>()]*?)(arcus-[a-z-]+/[\w./-]*?\.md)')) {
                    $Prefix = $M.Groups[1].Value
                    if ($Prefix -match '^([A-Za-z]:|/|~)') { Add-SkillPath $Opened ($Prefix + $M.Groups[2].Value) $RootFwd }
                    else { [void]$Opened.Add($M.Groups[2].Value) }
                }
            }
        }
    }
    return , $Opened
}

function Get-OpenedFromText([string]$Text) {
    $Opened = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($M in [regex]::Matches($Text.Replace([char]92, [char]47), '(arcus-[a-z-]+/(?:[\w.-]+/)*[\w.-]+\.md)')) { [void]$Opened.Add($M.Groups[1].Value) }
    return , $Opened
}

$Failed = 0
$Graded = 0
$OutDir = Join-Path ([IO.Path]::GetTempPath()) ("routing-transcripts-" + (Get-Date -Format "yyyyMMdd-HHmmss"))
New-Item -ItemType Directory -Path $OutDir | Out-Null
$Allowed = "Read,Glob,Grep,Skill,Edit,Write,Agent,TodoWrite,Bash(git *),Bash(node *),Bash(npm *),PowerShell(git *),PowerShell(node *),PowerShell(npm *)"

foreach ($C in $Cases) {
    $Created = @()
    if ($Agent -eq "claude") {
        $Dir = Join-Path ([IO.Path]::GetTempPath()) ("shop-api-" + [guid]::NewGuid().ToString("N").Substring(0, 8))
        $PrevOutputEncoding = $OutputEncoding
        $PrevConsoleEncoding = [Console]::OutputEncoding
        try {
            New-Project $C $Dir
            $CliArgs = @("-p", "--output-format", "stream-json", "--verbose", "--max-turns", "$MaxTurns",
                         "--max-budget-usd", "$MaxBudgetUsd", "--allowedTools", $Allowed, "--setting-sources", "project,local")
            if ($Model) { $CliArgs += @("--model", $Model) }
            # The prompt goes through stdin so non-ASCII text survives Windows argument quoting.
            $OutputEncoding = [Text.UTF8Encoding]::new($false)
            [Console]::OutputEncoding = $OutputEncoding
            Push-Location $Dir
            $ErrorActionPreference = "Continue"
            try { $Text = ($C.prompt | & claude @CliArgs 2>&1 | Out-String) } finally { Pop-Location; $ErrorActionPreference = "Stop" }
            [IO.File]::WriteAllText((Join-Path $OutDir "$($C.id).jsonl"), $Text)
            $Opened = Get-OpenedFromStreamJson $Text $Dir
            $Created = @($C.forbidCreated | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $Dir $_)) })
        } finally {
            $OutputEncoding = $PrevOutputEncoding
            [Console]::OutputEncoding = $PrevConsoleEncoding
            if (Test-Path -LiteralPath $Dir) { Remove-Item -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    } else {
        $JsonlPath = Join-Path $TranscriptDir "$($C.id).jsonl"
        $TranscriptPath = Join-Path $TranscriptDir "$($C.id).txt"
        if (Test-Path -LiteralPath $JsonlPath) {
            # A saved claude transcript: regrade it, taking the project root from its init event.
            $Text = Get-Content -LiteralPath $JsonlPath -Raw
            $Init = ($Text -split "`n" | Where-Object { $_ -match '"subtype":"init"' } | Select-Object -First 1 | ConvertFrom-Json)
            $Opened = Get-OpenedFromStreamJson $Text $Init.cwd
        } elseif (-not (Test-Path -LiteralPath $TranscriptPath)) {
            Write-Host "[FAIL] $($C.id): no transcript at $TranscriptPath" -ForegroundColor Red
            $Failed++
            continue
        } else {
            $Opened = Get-OpenedFromText (Get-Content -LiteralPath $TranscriptPath -Raw)
        }
    }
    $Graded++
    $Missing = @($C.expect | Where-Object { -not $Opened.Contains($_) })
    $Forbidden = @($C.forbid | Where-Object { $_ -and $Opened.Contains($_) })
    if ($Missing.Count -eq 0 -and $Forbidden.Count -eq 0 -and $Created.Count -eq 0) {
        Write-Host "[PASS] $($C.id)"
    } else {
        $Why = @()
        if ($Missing.Count) { $Why += "never opened $($Missing -join ', ')" }
        if ($Forbidden.Count) { $Why += "opened $($Forbidden -join ', ')" }
        if ($Created.Count) { $Why += "created $($Created -join ', ')" }
        Write-Host "[FAIL] $($C.id): $($Why -join '; ')" -ForegroundColor Red
        Write-Host "       opened: $((@($Opened) | Sort-Object) -join ', ')"
        $Failed++
    }
}

Write-Host "`nTranscripts: $OutDir"
if ($Graded -eq 0) { Write-Host "No case was graded." -ForegroundColor Red; exit 1 }
if ($Failed -gt 0) { Write-Host "$Failed of $($Cases.Count) routing case(s) failed." -ForegroundColor Red; exit 1 }
Write-Host "All $Graded routing cases passed."
exit 0
