#requires -Version 5.1

Set-StrictMode -Version Latest

# Numbers that are correct but unreadable are a reporting bug. These are the
# four conversions every script ends up reimplementing badly: byte counts,
# elapsed time, ranks, and "1 file" vs "3 files".

# Formatting must not follow the operator's locale - a report that says
# "1,5 GiB" on one machine and "1.5 GiB" on another is not comparable.
$script:Invariant = [System.Globalization.CultureInfo]::InvariantCulture

function Get-PluralForm {
    <#
    .SYNOPSIS
        Guesses the plural of an English noun.
    .DESCRIPTION
        Covers the regular cases only: consonant + y becomes -ies, sibilant
        endings take -es, everything else takes -s. Irregular nouns should be
        passed explicitly to Format-Plural rather than guessed at here.
    .EXAMPLE
        Get-PluralForm 'entry'   # entries
        Get-PluralForm 'batch'   # batches
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [ValidateNotNullOrEmpty()]
        [string] $Word
    )
    process {
        if ($Word -cmatch '[^aeiouAEIOU]y$') {
            return $Word.Substring(0, $Word.Length - 1) + 'ies'
        }
        if ($Word -match '(?i)(s|x|z|ch|sh)$') {
            return $Word + 'es'
        }
        return $Word + 's'
    }
}

function Format-ByteSize {
    <#
    .SYNOPSIS
        Renders a byte count in the largest unit that keeps it readable.
    .PARAMETER Decimal
        Use powers of 1000 and SI units (kB, MB) instead of powers of 1024 and
        binary units (KiB, MiB). Disk vendors count one way, filesystems the
        other, so the caller has to say which they mean.
    .EXAMPLE
        Format-ByteSize 1536          # 1.5 KiB
        Format-ByteSize 1500 -Decimal # 1.5 kB
        Format-ByteSize 512           # 512 B
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [double] $Bytes,

        [ValidateRange(0, 6)]
        [int] $Decimals = 1,

        [switch] $Decimal
    )
    process {
        if ($Decimal) {
            $base = 1000.0
            $units = @('B', 'kB', 'MB', 'GB', 'TB', 'PB', 'EB')
        }
        else {
            $base = 1024.0
            $units = @('B', 'KiB', 'MiB', 'GiB', 'TiB', 'PiB', 'EiB')
        }

        $isNegative = $Bytes -lt 0
        $value = [Math]::Abs($Bytes)

        # Step up while the *rounded* value would still fill a whole unit, so
        # 1023.6 B reads as "1.0 KiB" rather than "1024 B".
        $index = 0
        while ($index -lt ($units.Count - 1)) {
            $places = if ($index -eq 0) { 0 } else { $Decimals }
            if ([Math]::Round($value, $places) -lt $base) { break }
            $value = $value / $base
            $index++
        }

        # A count of whole bytes has no fractional part worth showing.
        $places = if ($index -eq 0) { 0 } else { $Decimals }
        $text = [Math]::Round($value, $places).ToString("F$places", $script:Invariant)
        if ($isNegative) { $text = "-$text" }

        return "$text $($units[$index])"
    }
}

function Format-Duration {
    <#
    .SYNOPSIS
        Renders a number of seconds as coarse human units.
    .PARAMETER Parts
        How many units to keep. The default of 2 gives "1d 3h" - enough to be
        useful, short enough to sit in a table cell.
    .EXAMPLE
        Format-Duration 7530     # 2h 5m
        Format-Duration 0.12     # 120ms
        Format-Duration 45       # 45s
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [double] $Seconds,

        [ValidateRange(1, 4)]
        [int] $Parts = 2
    )
    process {
        $isNegative = $Seconds -lt 0
        $total = [Math]::Abs($Seconds)

        if ($total -lt 1) {
            # Below a second, seconds are the wrong unit entirely.
            $ms = [long][Math]::Round($total * 1000)
            $out = "${ms}ms"
        }
        else {
            # [long] on a double rounds; flooring is what splitting units needs.
            $whole = [long][Math]::Floor($total)
            $days = [long][Math]::Floor($whole / 86400)
            $rest = $whole % 86400
            $hours = [long][Math]::Floor($rest / 3600)
            $rest = $rest % 3600
            $minutes = [long][Math]::Floor($rest / 60)
            $secs = $rest % 60

            $pieces = @()
            if ($days -gt 0) { $pieces += "${days}d" }
            if ($hours -gt 0) { $pieces += "${hours}h" }
            if ($minutes -gt 0) { $pieces += "${minutes}m" }
            if ($secs -gt 0) { $pieces += "${secs}s" }
            if ($pieces.Count -eq 0) { $pieces = @('0s') }

            $out = ($pieces | Select-Object -First $Parts) -join ' '
        }

        if ($isNegative) { $out = "-$out" }
        return $out
    }
}

function Format-Ordinal {
    <#
    .SYNOPSIS
        Appends the English ordinal suffix to an integer.
    .DESCRIPTION
        The teens are the trap: 11, 12 and 13 take -th even though they end in
        1, 2 and 3, and that applies at every hundred (111th, 212th).
    .EXAMPLE
        Format-Ordinal 1    # 1st
        Format-Ordinal 11   # 11th
        Format-Ordinal 21   # 21st
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [long] $Number
    )
    process {
        $abs = [Math]::Abs($Number)
        $lastTwo = $abs % 100

        if ($lastTwo -ge 11 -and $lastTwo -le 13) {
            $suffix = 'th'
        }
        else {
            switch ($abs % 10) {
                1 { $suffix = 'st' }
                2 { $suffix = 'nd' }
                3 { $suffix = 'rd' }
                default { $suffix = 'th' }
            }
        }

        return "$Number$suffix"
    }
}

function Format-Plural {
    <#
    .SYNOPSIS
        Agrees a noun with a count.
    .DESCRIPTION
        Only a count of exactly one takes the singular; zero and negative
        counts take the plural ("0 files", "-1 files").
    .PARAMETER Plural
        The plural form. Guessed with Get-PluralForm when omitted, which only
        handles regular nouns - pass it for anything irregular.
    .PARAMETER NoCount
        Return just the agreed word, without the number in front.
    .EXAMPLE
        Format-Plural 1 'file'                  # 1 file
        Format-Plural 3 'entry'                 # 3 entries
        Format-Plural 2 'person' 'people'       # 2 people
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, Position = 0)]
        [long] $Count,

        [Parameter(Mandatory, Position = 1)]
        [ValidateNotNullOrEmpty()]
        [string] $Singular,

        [Parameter(Position = 2)]
        [string] $Plural,

        [switch] $NoCount
    )

    if ([string]::IsNullOrEmpty($Plural)) {
        $Plural = Get-PluralForm -Word $Singular
    }

    $word = if ([Math]::Abs($Count) -eq 1) { $Singular } else { $Plural }

    if ($NoCount) { return $word }
    return "$Count $word"
}

function Format-RelativeTime {
    <#
    .SYNOPSIS
        Describes a timestamp relative to a reference time.
    .PARAMETER Reference
        What to measure against. Defaults to now (UTC); pass it explicitly to
        get a deterministic result.
    .EXAMPLE
        Format-RelativeTime ([datetime]'2026-01-01') -Reference ([datetime]'2026-01-01T03:00:00')
        # 3 hours ago
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, Position = 0)]
        [datetime] $Timestamp,

        [datetime] $Reference = [datetime]::UtcNow
    )
    process {
        $delta = ($Reference - $Timestamp).TotalSeconds
        $secs = [Math]::Abs($delta)
        $isFuture = $delta -lt 0

        # Boundaries are deliberately fuzzy: "an hour ago" is a better answer
        # for 68 minutes than "1 hour ago" would be for 61.
        if ($secs -lt 45) { return 'just now' }

        $minutes = $secs / 60
        $hours = $secs / 3600
        $days = $secs / 86400

        if ($secs -lt 90) { $phrase = 'a minute' }
        elseif ($minutes -lt 45) { $phrase = Format-Plural ([long][Math]::Round($minutes)) 'minute' }
        elseif ($minutes -lt 90) { $phrase = 'an hour' }
        elseif ($hours -lt 22) { $phrase = Format-Plural ([long][Math]::Round($hours)) 'hour' }
        elseif ($hours -lt 36) { $phrase = 'a day' }
        elseif ($days -lt 26) { $phrase = Format-Plural ([long][Math]::Round($days)) 'day' }
        elseif ($days -lt 45) { $phrase = 'a month' }
        elseif ($days -lt 320) { $phrase = Format-Plural ([long][Math]::Round($days / 30.44)) 'month' }
        elseif ($days -lt 548) { $phrase = 'a year' }
        else { $phrase = Format-Plural ([long][Math]::Round($days / 365.25)) 'year' }

        if ($isFuture) { return "in $phrase" }
        return "$phrase ago"
    }
}

Export-ModuleMember -Function @(
    'Format-ByteSize',
    'Format-Duration',
    'Format-Ordinal',
    'Format-Plural',
    'Format-RelativeTime',
    'Get-PluralForm'
)
