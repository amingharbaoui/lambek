function Invoke-LambekWarmUpPiece {
    param([pscustomobject] $Piece)

    # Quietly: no progress lines for a request nobody sent, and a piece that fails only means a slower first request
    $handler = $script:ProgressHandler
    $script:ProgressHandler = $null
    try {
        switch ($Piece.Work) {
            'System' { $null = Get-LambekSystemVocabulary; $null = Get-LambekEntityRule }
            'Knowledge' { $null = Get-LambekKnowledge }
            'Facts' { $null = Get-LambekFactBase }
            'Memory' { $null = Get-LambekMemoryStore; $null = Get-LambekPursuitStore }
            'Router' { $null = Get-LambekRoute -Text 'bonjour' -Language 'fr' }
            'Forms' { $null = Get-LambekFormModel -Language $Piece.Language }
            'Parts' { $null = Get-LambekPartType -Language $Piece.Language }
            'Lexicon' { $null = Get-LambekLexicon -Language $Piece.Language; $null = Get-LambekGrammarLexicon -Language $Piece.Language }
            'Index' { $null = Get-LambekActionIndex -Language $Piece.Language; $null = Get-LambekExampleMemory -Language $Piece.Language }
            'Dictionary' { Get-LambekDictionary -Language $Piece.Language -Background }
            'Speech' { $null = Get-LambekFluency -Language $Piece.Language; $null = Get-LambekSpeechFusion -Language $Piece.Language }
            'Domain' { $null = Get-LambekDomainSense -Language $Piece.Language }
            'Plan' { $null = New-LambekPlan -Text $Piece.Text | ConvertTo-LambekAnswer }
        }
    }
    catch { Write-Verbose "Warm-up: $($_.Exception.Message)" }
    finally { $script:ProgressHandler = $handler }
}
