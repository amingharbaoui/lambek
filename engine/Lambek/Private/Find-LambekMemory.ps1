function Find-LambekMemory {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string] $Text = '',

        [string] $Language = 'auto',

        [string[]] $Structure = @(),

        [ValidateRange(1, 100)]
        [int] $First = 5,

        [LambekMemory] $Memory
    )

    if (-not $Memory) { $Memory = Get-LambekMemoryStore }
    if ($Memory.Count -eq 0) { return @() }
    $terms = [string[]] @()
    if ($Text.Trim()) { $terms = (Get-LambekMemoryTerm -Text $Text -Language $Language).Terms }
    $found = $Memory.Recall($terms, $Text, [string[]] @($Structure), (Get-LambekMemoryTime), $First, '')

    foreach ($recall in $found) {
        # The part of the words of the request the memory holds too
        $shared = @($terms | Where-Object { $_ -in $recall.Item.Terms } | Select-Object -Unique).Count
        $coverage = 0.0
        if ($terms.Count -gt 0) { $coverage = $shared / @($terms | Select-Object -Unique).Count }
        [pscustomobject]@{
            PSTypeName  = 'Lambek.Memory'
            Id          = $recall.Item.Id
            Kind        = $recall.Item.Kind
            Text        = $recall.Item.Text
            Language    = $recall.Item.Language
            Score       = [math]::Round($recall.Score, 5)
            Lexical     = [math]::Round($recall.Lexical, 3)
            Shape       = [math]::Round($recall.Shape, 3)
            Meaning     = [math]::Round($recall.Meaning, 3)
            Shared      = $shared
            Coverage    = [math]::Round($coverage, 3)
            Activation  = [math]::Round($recall.Activation, 3)
            Probability = [math]::Round($recall.Probability, 3)
            Uses        = $recall.Item.Uses.Count
            LastUsed    = [datetime]::UnixEpoch.AddSeconds(($recall.Item.Uses | Measure-Object -Maximum).Maximum)
            Payload     = $recall.Item.Payload
        }
    }
}
