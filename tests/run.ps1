#requires -Version 5.1
<#
    A dependency-free test runner: pwsh -File tests/run.ps1

    Pester would be the idiomatic choice, but it is a heavy dependency for a
    module that is four pure functions, and it is not installed by default on
    Windows PowerShell 5.1 - one of the two hosts this module supports.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$moduleRoot = Join-Path (Split-Path -Parent $PSScriptRoot) 'PSHumanize'
Import-Module (Join-Path $moduleRoot 'PSHumanize.psd1') -Force

$script:Passed = 0
$script:Failures = @()

function Expect {
    param(
        [Parameter(Mandatory, Position = 0)] [string] $Name,
        [Parameter(Mandatory, Position = 1)] [AllowEmptyString()] $Actual,
        [Parameter(Mandatory, Position = 2)] [AllowEmptyString()] $Expected
    )
    if ($Actual -ceq $Expected) {
        $script:Passed++
    }
    else {
        $script:Failures += "$Name`n      expected: '$Expected'`n      actual:   '$Actual'"
    }
}

function ExpectThrows {
    param(
        [Parameter(Mandatory, Position = 0)] [string] $Name,
        [Parameter(Mandatory, Position = 1)] [scriptblock] $Body
    )
    try {
        & $Body
        $script:Failures += "$Name (expected a terminating error, none thrown)"
    }
    catch {
        $script:Passed++
    }
}

# --- Format-ByteSize -------------------------------------------------------

Expect 'zero bytes' (Format-ByteSize 0) '0 B'
Expect 'whole bytes carry no decimals' (Format-ByteSize 512) '512 B'
Expect 'exactly one KiB' (Format-ByteSize 1024) '1.0 KiB'
Expect 'one and a half KiB' (Format-ByteSize 1536) '1.5 KiB'
Expect 'a value that rounds up into the next unit' (Format-ByteSize 1023.6) '1.0 KiB'
Expect 'just below the rounding boundary stays in bytes' (Format-ByteSize 1023.4) '1023 B'
Expect 'megabytes' (Format-ByteSize (5 * 1024 * 1024)) '5.0 MiB'
Expect 'gigabytes' (Format-ByteSize (3.25 * 1024 * 1024 * 1024)) '3.2 GiB'
Expect 'decimals are configurable' (Format-ByteSize 1536 -Decimals 3) '1.500 KiB'
Expect 'zero decimals' (Format-ByteSize 1536 -Decimals 0) '2 KiB'
Expect 'SI units on request' (Format-ByteSize 1500 -Decimal) '1.5 kB'
Expect 'SI and binary differ' (Format-ByteSize 1024 -Decimal) '1.0 kB'
Expect 'negative sizes keep their sign' (Format-ByteSize -2048) '-2.0 KiB'
Expect 'the largest unit does not overflow' (Format-ByteSize ([double]::Parse('1e21'))) '867.4 EiB'
Expect 'accepts pipeline input' (2048 | Format-ByteSize) '2.0 KiB'
ExpectThrows 'decimals out of range is rejected' { Format-ByteSize 1024 -Decimals 9 }

# --- Format-Duration ------------------------------------------------------

Expect 'zero seconds' (Format-Duration 0) '0ms'
Expect 'sub-second falls back to milliseconds' (Format-Duration 0.12) '120ms'
Expect 'seconds only' (Format-Duration 45) '45s'
Expect 'minutes and seconds' (Format-Duration 125) '2m 5s'
Expect 'hours and minutes, seconds trimmed by Parts' (Format-Duration 7530) '2h 5m'
Expect 'three parts on request' (Format-Duration 7530 -Parts 3) '2h 5m 30s'
Expect 'days lead' (Format-Duration 97200) '1d 3h'
Expect 'empty units are skipped, not padded' (Format-Duration 86460) '1d 1m'
Expect 'an exact hour reports one unit' (Format-Duration 3600) '1h'
Expect 'an exact day reports one unit' (Format-Duration 86400) '1d'
Expect 'fractional seconds are floored, not rounded' (Format-Duration 59.9) '59s'
Expect 'negative durations keep their sign' (Format-Duration -125) '-2m 5s'
Expect 'accepts pipeline input' (125 | Format-Duration) '2m 5s'
ExpectThrows 'parts out of range is rejected' { Format-Duration 125 -Parts 9 }

# --- Format-Ordinal ------------------------------------------------------

Expect 'first' (Format-Ordinal 1) '1st'
Expect 'second' (Format-Ordinal 2) '2nd'
Expect 'third' (Format-Ordinal 3) '3rd'
Expect 'fourth' (Format-Ordinal 4) '4th'
Expect 'eleventh is not eleven-st' (Format-Ordinal 11) '11th'
Expect 'twelfth is not twelve-nd' (Format-Ordinal 12) '12th'
Expect 'thirteenth is not thirteen-rd' (Format-Ordinal 13) '13th'
Expect 'twenty-first' (Format-Ordinal 21) '21st'
Expect 'twenty-second' (Format-Ordinal 22) '22nd'
Expect 'twenty-third' (Format-Ordinal 23) '23rd'
Expect 'hundred-and-first' (Format-Ordinal 101) '101st'
Expect 'the teens repeat at every hundred' (Format-Ordinal 111) '111th'
Expect 'and at every thousand' (Format-Ordinal 1012) '1012th'
Expect 'zeroth' (Format-Ordinal 0) '0th'
Expect 'negative ranks use the magnitude' (Format-Ordinal -1) '-1st'
Expect 'accepts pipeline input' (3 | Format-Ordinal) '3rd'

# --- Get-PluralForm / Format-Plural ---------------------------------------

Expect 'regular noun' (Get-PluralForm 'file') 'files'
Expect 'consonant plus y becomes ies' (Get-PluralForm 'entry') 'entries'
Expect 'vowel plus y just takes s' (Get-PluralForm 'day') 'days'
Expect 'sibilant takes es' (Get-PluralForm 'batch') 'batches'
Expect 'x takes es' (Get-PluralForm 'box') 'boxes'
Expect 's takes es' (Get-PluralForm 'class') 'classes'
Expect 'sh takes es' (Get-PluralForm 'hash') 'hashes'

Expect 'one takes the singular' (Format-Plural 1 'file') '1 file'
Expect 'zero takes the plural' (Format-Plural 0 'file') '0 files'
Expect 'many take the plural' (Format-Plural 3 'file') '3 files'
Expect 'the plural is guessed' (Format-Plural 3 'entry') '3 entries'
Expect 'an explicit plural wins' (Format-Plural 2 'person' 'people') '2 people'
Expect 'an explicit plural is ignored at one' (Format-Plural 1 'person' 'people') '1 person'
Expect 'minus one is still singular' (Format-Plural -1 'file') '-1 file'
Expect 'the count can be suppressed' (Format-Plural 3 'file' -NoCount) 'files'
ExpectThrows 'an empty noun is rejected' { Format-Plural 1 '' }

# --- Format-RelativeTime --------------------------------------------------

$now = [datetime]'2026-06-15T12:00:00Z'
function Ago { param([double] $Seconds) Format-RelativeTime $now.AddSeconds(-$Seconds) -Reference $now }

Expect 'a few seconds is just now' (Ago 10) 'just now'
Expect 'the just-now boundary' (Ago 44) 'just now'
Expect 'a minute' (Ago 60) 'a minute ago'
Expect 'several minutes' (Ago 600) '10 minutes ago'
Expect 'an hour' (Ago 3600) 'an hour ago'
Expect 'several hours' (Ago 10800) '3 hours ago'
Expect 'a day' (Ago 86400) 'a day ago'
Expect 'several days' (Ago (5 * 86400)) '5 days ago'
Expect 'a month' (Ago (35 * 86400)) 'a month ago'
Expect 'several months' (Ago (100 * 86400)) '3 months ago'
Expect 'a year' (Ago (400 * 86400)) 'a year ago'
Expect 'several years' (Ago (1200 * 86400)) '3 years ago'
Expect 'the fuzzy-minute boundary holds' (Ago 89) 'a minute ago'
Expect 'and gives way to a count just past it' (Ago 91) '2 minutes ago'
Expect 'the future reads forward' (Format-RelativeTime $now.AddSeconds(600) -Reference $now) 'in 10 minutes'
Expect 'a future hour reads forward' (Format-RelativeTime $now.AddSeconds(3600) -Reference $now) 'in an hour'
Expect 'the same instant is just now' (Format-RelativeTime $now -Reference $now) 'just now'

# --- report ---------------------------------------------------------------

$total = $script:Passed + $script:Failures.Count
if ($script:Failures.Count -eq 0) {
    Write-Output "all $total checks passed"
    exit 0
}

Write-Output "$($script:Failures.Count) of $total checks FAILED:"
foreach ($f in $script:Failures) { Write-Output "  - $f" }
exit 1
