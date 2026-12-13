function ConvertTo-LambekHostPlan {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Id,

        [Parameter(Mandatory)]
        [pscustomobject] $Plan
    )

    $steps = foreach ($step in $Plan.Steps) {
        # Parameters in human and exact form
        $units = (Get-LambekLexicon -Language $step.Language).Answer.Units
        $human = [ordered]@{}
        $exact = [ordered]@{}
        foreach ($name in $step.Parameters.Keys) {
            $human[$name] = Format-LambekHumanValue -Name $name -Value $step.Parameters[$name] -Units $units
            $exact[$name] = Format-LambekValue -Value $step.Parameters[$name]
        }

        # Every parameter of the action, so the app can show and edit them
        $schema = @()
        if ($step.Action) {
            $action = (Get-LambekAction -Id $step.Action).Action
            $schema = @(foreach ($parameter in $action.Parameters) {
                    $kind = 'text'
                    $choices = @()
                    if ($parameter.ContainsKey('Words')) {
                        $kind = 'choice'
                        $choices = @($parameter.Words.Values | Select-Object -Unique)
                    }
                    elseif (@($parameter.Entities) -contains 'size') { $kind = 'size' }
                    elseif (@($parameter.Entities) -contains 'duration') { $kind = 'duration' }

                    [ordered]@{
                        name     = $parameter.Name
                        kind     = $kind
                        choices  = $choices
                        required = ($parameter.ContainsKey('Required') -and $parameter.Required)
                    }
                })
        }

        # What Lambek offers to answer its question, when the value it asks for is one of a few known ones ("Which log?":
        # its own audit log, or log files in a folder): a value set as it is, or a sentence said in its place; one of
        # them may be the one it takes when the person says it does not matter
        $offers = @()
        # A question for one server ("On WIN01, which folder?") offers the folders of that server and nothing there;
        # the answer is for that server alone
        $asked = @(if ($Plan.PSObject.Properties['ServerQuestions']) { $Plan.ServerQuestions | Select-Object -First 1 | Where-Object { $_.Step -eq $step.Step } })
        # A change asked with a doubt ("supprime peut-etre les .log"): the request said without it, sent as it is, or
        # nothing done, which is also what Lambek takes when the person passes
        $doubt = $null
        if ($step.PSObject.Properties['Doubt'] -and $step.Doubt -and $step.Status -eq 'NeedsInput') { $doubt = Get-LambekDoubt -Text $Plan.Original -Language $step.Language }
        if ($doubt -and $doubt.Without) {
            $said = (Get-LambekLexicon -Language $step.Language).Answer
            $offers = @(
                [ordered]@{ name = 'Doubt'; label = $doubt.Without; value = $null; say = $doubt.Without; send = $true; default = $false }
                [ordered]@{ name = 'Doubt'; label = $said.DoNothing; value = $null; stop = $true; reply = $said.DidNothing; default = $true }
            )
        }
        elseif ($asked.Count -gt 0) {
            $offers = @(foreach ($offer in $asked[0].Offers) {
                    # (an offer may send a request instead: the request written right, when a server name was not)
                    [ordered]@{ name = $asked[0].Name; label = $offer.label; value = $offer.value; say = $offer['say']; send = [bool] $offer['send']; default = $offer.default; server = $asked[0].Server }
                })
        }
        elseif ($step.Action -and $step.Status -eq 'NeedsInput') {
            $offers = @(foreach ($parameter in $action.Parameters) {
                    if (-not $parameter.ContainsKey('Choices') -or $step.Parameters.Contains($parameter.Name)) { continue }
                    foreach ($choice in $parameter.Choices) {
                        $label = $choice.Label['en']
                        if ($choice.Label.ContainsKey($step.Language)) { $label = $choice.Label[$step.Language] }
                        $say = $null
                        if ($choice.ContainsKey('Say')) {
                            $say = $choice.Say['en']
                            if ($choice.Say.ContainsKey($step.Language)) { $say = $choice.Say[$step.Language] }
                        }
                        # (a choice may send its request at once; on servers, the request names them as the plan did)
                        $send = [bool] $choice['Send']
                        $targets = @(Get-LambekPlanTarget -Plan $Plan)
                        if ($send -and $say -and $targets.Count -gt 0) {
                            $answer = (Get-LambekLexicon -Language $step.Language).Answer
                            $say = "$say $($answer.OnTarget -f (Join-LambekServerName -Names $targets -And $answer.And))"
                        }
                        # (the one Lambek takes when told it does not matter)
                        [ordered]@{ name = $parameter.Name; label = $label; value = $choice['Value']; say = $say; send = $send; default = [bool] $choice['Default'] }
                    }
                })
        }

        $violations = @()
        if ($step.Check) {
            $violations = @($step.Check.Violations | ForEach-Object { [ordered]@{ rule = $_.Rule; line = $_.Line; text = $_.Text } })
        }

        $title = $null
        if ($step.Action) { $title = Get-LambekTitle -Action (Get-LambekAction -Id $step.Action).Action -Language $step.Language }

        # The GPS panel of the choice: signals, margin and its protection level, residuals, probability, and the verdict
        $integrity = $null
        $gps = $null
        if ($step.PSObject.Properties['Reading'] -and $step.Reading -and $step.Reading.Integrity -and $step.Reading.Integrity.PSObject.Properties['Gps']) { $gps = $step.Reading.Integrity.Gps }
        if ($gps) {
            $integrity = [ordered]@{
                signals = $gps.Signals; independent = $gps.Independent; margin = $gps.Margin; sigma = $gps.Sigma
                protection = $gps.Protection; chiSquare = $gps.ChiSquare; limit = $gps.Limit; probability = $gps.Probability
                needed = $gps.Needed; conflict = $gps.Conflict; available = $gps.Available; reasons = @($gps.Reasons)
            }
        }

        [ordered]@{
            step       = $step.Step
            title      = $title
            clause     = $step.Clause
            language   = $step.Language
            status     = $step.Status
            action     = $step.Action
            risk       = $step.Risk
            confidence = $step.Confidence
            types      = Format-LambekShownType -Step $step
            parameters = $human
            exact      = $exact
            schema     = $schema
            questions  = @($step.Questions)
            offers     = $offers
            output     = $step.Output
            script     = $step.Script
            safe       = ($null -ne $step.Check -and $step.Check.IsValid)
            violations = $violations
            integrity  = $integrity
        }
    }

    return [ordered]@{
        id        = $Id
        status    = $Plan.Status
        risk      = $Plan.Risk
        answer    = ConvertTo-LambekAnswer -Plan $Plan -Brief
        sentences = @(foreach ($number in $Plan.Order) {
                $item = $Plan.Steps[$number - 1]
                if ($item.Action) { Get-LambekStepSentence -Step $item -Language $item.Language -Units (Get-LambekLexicon -Language $item.Language).Answer.Units }
            })
        questions = @($Plan.Questions)
        steps     = @($steps)
        edges     = @($Plan.Edges | ForEach-Object { [ordered]@{ from = $_.From; to = $_.To; reason = $_.Reason } })
        order     = @($Plan.Order)
        levels    = @($Plan.Levels | ForEach-Object { , @($_) })
        cycles    = @($Plan.Cycles | ForEach-Object { , @($_) })
        planHash  = $Plan.PlanHash
        trace     = @(Get-LambekTraceItem -Plan $Plan)
        # The servers it is for (none: this machine)
        # (with the folder each one works in, so the app can say where what it shows comes from)
        targets   = @(if ($Plan.PSObject.Properties['Targets']) {
                $Plan.Targets | ForEach-Object { [ordered]@{ name = $_.Name; system = $_.System; transport = $_.Transport; folder = Get-LambekServerFolder -Plan $Plan -Server $_.Name } }
            })
    }
}

function Get-LambekTraceItem {
    param([pscustomobject] $Plan)

    if (-not $Plan.PSObject.Properties['Trace']) { return }
    foreach ($item in $Plan.Trace) {
        [ordered]@{ stage = $item.Stage; step = $item.Step; detail = $item.Detail; ms = $item.Milliseconds }
    }
}

function Get-LambekServerFolder {
    # The folder a plan works in on one server: the first folder its first step names there (said, or the only one of
    # that server); nothing when it names none
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject] $Plan,

        [Parameter(Mandatory)]
        [string] $Server
    )

    $step = @($Plan.Steps | Where-Object { $_.Action })[0]
    if (-not $step) { return $null }
    $parameters = Get-LambekServerParameter -Plan $Plan -Step $step -Server $Server
    foreach ($parameter in (Get-LambekAction -Id $step.Action).Action.Parameters) {
        if (@($parameter['Entities']) -contains 'path' -and $parameters.Contains($parameter['Name'])) { return [string] $parameters[$parameter['Name']] }
    }
    return $null
}
