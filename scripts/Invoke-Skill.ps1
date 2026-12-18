<#
.SYNOPSIS
PowerShell runner for standalone skill repository api-idempotency-retry-safety.
#>
[CmdletBinding()]
param(
    [ValidateSet('Info', 'Checklist', 'Template', 'Validate', 'InstallLocal')]
    [string]$Mode = 'Info',
    [string]$Path = '',
    [string]$TargetDir = '.agents/skills/api-idempotency-retry-safety'
)

$ErrorActionPreference = 'Stop'
$SkillId = '029'
$SkillSlug = 'api-idempotency-retry-safety'
$RepoUrl = 'https://github.com/vbc-official/api-idempotency-retry-safety.git'

$RequiredInputs = @(
    @{ Field = 'Protected Endpoints'; Detail = 'List of mutating routes (POST/PATCH/DELETE) requiring Idempotency-Key headers.' },
    @{ Field = 'Backing Store'; Detail = 'Transactional SQL database (PostgreSQL/MySQL) or Redis cluster with persistence.' },
    @{ Field = 'Retention Window'; Detail = 'How long keys remain valid (commonly 24 hours to 7 days) before expiration/pruning.' },
    @{ Field = 'Conflict Policy'; Detail = 'Behavior for concurrent in-flight duplicates (409 Conflict with Retry-After vs short poll).' }
)
$Checklist = @(
    'Idempotency middleware/service with atomic lock acquisition and SHA-256 payload hashing.',
    'Database migration or Redis key schema with TTL cleanup.',
    'Concurrency test firing 10 simultaneous identical requests and asserting exactly 1 business mutation.',
    'Mismatch test verifying 422/409 when reusing a key with a modified body.'
)

switch ($Mode) {
    'Info' {
        [PSCustomObject]@{
            Id = $SkillId
            Slug = $SkillSlug
            Title = 'Idempotency Keys and Safe Retry Semantics for Payments and Writes'
            Category = 'Backend & API Architecture'
            RequiredInputs = $RequiredInputs.Count
            ChecklistItems = $Checklist.Count
            CloneCommand = "git clone $RepoUrl $TargetDir"
        } | Format-List
    }
    'Checklist' {
        for ($i = 0; $i -lt $Checklist.Count; $i++) {
            Write-Output ("{0}. [ ] {1}" -f ($i + 1), $Checklist[$i])
        }
    }
    'Template' {
        $outPath = if ($Path) { $Path } else { "$SkillSlug-input.json" }
        $tpl = [ordered]@{}
        foreach ($item in $RequiredInputs) { $tpl[$item.Field] = '' }
        $tpl | ConvertTo-Json -Depth 4 | Set-Content -Path $outPath -Encoding UTF8
        Write-Output "Created template at $outPath"
    }
    'Validate' {
        if (-not $Path -or -not (Test-Path $Path)) { throw "Provide an existing JSON file via -Path." }
        $payload = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $missing = @()
        $present = @()
        foreach ($item in $RequiredInputs) {
            $f = $item.Field
            $val = $payload.$f
            if ($null -eq $val -or [string]::IsNullOrWhiteSpace([string]$val)) { $missing += $f } else { $present += $f }
        }
        [PSCustomObject]@{ Skill = $SkillSlug; Ready = ($missing.Count -eq 0); Present = $present; Missing = $missing } | ConvertTo-Json -Depth 4
        if ($missing.Count -gt 0) { exit 2 }
    }
    'InstallLocal' {
        git clone $RepoUrl $TargetDir
    }
}
