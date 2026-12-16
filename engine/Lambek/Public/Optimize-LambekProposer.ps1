function Optimize-LambekProposer {
    <#
    .SYNOPSIS
        Trains the optional proposer (a very small transformer) on the examples of the loaded packs and writes it.
        The proposer never decides: it only suggests an example sentence when Lambek did not understand a request.
    .EXAMPLE
        Optimize-LambekProposer -Path ./bench/requests.json -OutFile ./engine/Lambek/Data/proposer.json
    #>
    [CmdletBinding()]
    param(
        # The benchmark: two thirds of its calibration split are learned, one third is held out for the threshold.
        # Its test split is never read here
        [string] $Path,

        [string] $OutFile,

        # How many variations of each example sentence are made
        [ValidateRange(1, 200)]
        [int] $Variations = 8,

        [ValidateRange(1, 500)]
        [int] $Epochs = 8,

        [ValidateRange(8, 256)]
        [int] $Dimension = 32,

        [ValidateRange(1, 4)]
        [int] $Layers = 1,

        [uint64] $Seed = 20260,

        # A proposal must be right this often on the held-out requests
        [ValidateRange(0.5, 1.0)]
        [double] $Precision = 0.9
    )

    if ($script:Packs.Count -eq 0) { throw 'No pack is loaded: the proposer learns from the examples of the packs.' }
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $process = [System.Diagnostics.Process]::GetCurrentProcess()
    $processorStart = $process.TotalProcessorTime.TotalSeconds
    $random = [LambekXorShift]::new($Seed)

    # The classes: every action of the packs, then "none"
    $actions = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($pack in $script:Packs.Values) { foreach ($action in $pack.Actions) { [void] $actions.Add($action.Id) } }
    $classes = [string[]] (@($actions) + @('none'))
    $model = [LambekTransformer]::Create(4096, $Dimension, 4, $Layers, 2 * $Dimension, 32, $classes, $Seed, 0.0)

    # What is learned: the sentences of the packs, then the requests of the benchmark that are not held out
    $seeds = [System.Collections.Generic.List[object]]::new()
    foreach ($source in Get-LambekProposerSeed) { $seeds.Add($source) }
    $heldOut = [System.Collections.Generic.List[object]]::new()
    if ($Path) {
        $number = 0
        foreach ($case in Get-LambekBenchmarkCase -Path $Path -Split 'calibration') {
            $label = Get-LambekProposerLabel -Case $case -Classes $classes
            if (-not $label) { continue }
            $entry = [pscustomobject]@{ Words = [LambekTransformerText]::Words($case.Text); Label = $label; Language = [string] $case.Language; Verbs = @() }
            if ($number % 3 -eq 2) { $heldOut.Add($entry) } else { $seeds.Add($entry) }
            $number++
        }
    }

    # Each sentence as it is, then its variations
    $forms = @{}
    foreach ($language in Get-LambekAvailableLanguage) { $forms[$language] = Get-LambekProposerForm -Language $language }
    $foreign = Get-LambekProposerForeignWord -Seeds $seeds
    $samples = [System.Collections.Generic.List[object]]::new()
    foreach ($source in $seeds) {
        $samples.Add([pscustomobject]@{ Words = [string[]] $source.Words; Label = $source.Label })
        $own = $null
        if ($forms.ContainsKey($source.Language)) { $own = $forms[$source.Language] }
        $others = [string[]] @()
        if ($foreign.ContainsKey($source.Label)) { $others = $foreign[$source.Label] }
        for ($k = 0; $k -lt $Variations; $k++) {
            $samples.Add([pscustomobject]@{ Words = [LambekTransformerText]::Vary([string[]] $source.Words, $random, $own, $others); Label = $source.Label })
        }
    }
    $positive = $samples.Count

    # Sentences that ask for nothing Lambek does
    foreach ($sample in Get-LambekProposerNone -Seeds $seeds -Random $random -Count ([int] ($positive * 0.3)) -Variations $Variations) { $samples.Add($sample) }

    # A fixed, shuffled order; then the training itself
    $order = [LambekTransformerText]::Shuffle($samples.Count, $random)
    $inputs = [int[][][]]::new($samples.Count)
    $labels = [int[]]::new($samples.Count)
    for ($i = 0; $i -lt $order.Length; $i++) {
        $sample = $samples[$order[$i]]
        $inputs[$i] = $model.EncodeWords([string[]] $sample.Words)
        $labels[$i] = $model.ClassIndex($sample.Label)
    }
    $prepared = $clock.Elapsed.TotalSeconds
    $process.Refresh()
    $processorPrepared = $process.TotalProcessorTime.TotalSeconds
    $losses = $model.Fit($inputs, $labels, $Epochs, 32, 0.003, $null)
    $trained = $clock.Elapsed.TotalSeconds - $prepared
    $process.Refresh()
    $processorTrained = $process.TotalProcessorTime.TotalSeconds

    # Held out: the third of the benchmark kept aside, each request as typed and with typing mistakes.
    # Without a benchmark: new variations of the sentences of the packs (a weaker check, they look like the training)
    $checks = [System.Collections.Generic.List[object]]::new()
    $checkRandom = [LambekXorShift]::new($Seed + 1)
    if ($heldOut.Count -gt 0) {
        foreach ($entry in $heldOut) {
            $checks.Add($entry)
            for ($k = 0; $k -lt 2; $k++) {
                $words = [string[]] $entry.Words.Clone()
                for ($mistake = 0; $mistake -le $k; $mistake++) {
                    $at = $checkRandom.NextInt($words.Length)
                    $words[$at] = [LambekTransformerText]::Misspell($words[$at], $checkRandom)
                }
                $checks.Add([pscustomobject]@{ Words = $words; Label = $entry.Label })
            }
        }
    }
    else {
        foreach ($source in $seeds) {
            $checks.Add([pscustomobject]@{ Words = [LambekTransformerText]::Vary([string[]] $source.Words, $checkRandom, $null, [string[]] @()); Label = $source.Label })
        }
        foreach ($sample in Get-LambekProposerNone -Seeds $seeds -Random $checkRandom -Count ([int] ($seeds.Count * 0.3)) -Variations 1) { $checks.Add($sample) }
    }

    # The threshold: the lowest one at which a proposal is right often enough
    $measure = Measure-LambekProposer -Model $model -Checks $checks.ToArray()
    $model.Threshold = [LambekTransformer]::Calibrate($measure.Confidence, $measure.Right, $Precision)
    $kept = Measure-LambekProposer -Model $model -Checks $checks.ToArray()

    # What the file says about itself (no date: the same data gives the same file)
    $model.Notes['Samples'] = "$($samples.Count)"
    $model.Notes['Seeds'] = "$($seeds.Count)"
    $model.Notes['HeldOut'] = "$($checks.Count)"
    $model.Notes['HeldOutSource'] = $(if ($heldOut.Count -gt 0) { 'benchmark' } else { 'variations' })
    $model.Notes['HeldOutPrecision'] = $kept.Precision.ToString('0.0000', [cultureinfo]::InvariantCulture)
    $model.Notes['HeldOutProposed'] = "$($kept.Proposed)"
    $model.Notes['Epochs'] = "$Epochs"
    $model.Notes['Variations'] = "$Variations"
    if ($OutFile) { [System.IO.File]::WriteAllText($OutFile, $model.Save(), [System.Text.UTF8Encoding]::new($false)) }

    [pscustomobject]@{
        PSTypeName       = 'Lambek.Proposer'
        Classes          = $classes
        Seeds            = $seeds.Count
        Samples          = $samples.Count
        Loss             = [math]::Round($losses[$losses.Length - 1], 4)
        HeldOut          = $checks.Count
        HeldOutTop1      = $kept.Top1
        HeldOutTop3      = $kept.Top3
        Threshold        = [math]::Round($model.Threshold, 4)
        HeldOutProposed  = $kept.Proposed
        HeldOutPrecision = $kept.Precision
        PrepareSeconds   = [math]::Round($prepared, 1)
        TrainSeconds     = [math]::Round($trained, 1)
        # Processor time: what the work costs when the machine does nothing else
        PrepareProcessor = [math]::Round($processorPrepared - $processorStart, 1)
        TrainProcessor   = [math]::Round($processorTrained - $processorPrepared, 1)
        Model            = $model
    }
}
