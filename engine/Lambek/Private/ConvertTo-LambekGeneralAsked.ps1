function ConvertTo-LambekGeneralAsked {
    param([pscustomobject] $Reading, [pscustomobject] $Request)

    # A question about anything: what was told with that verb, about that one, and that says what is asked
    # ("qu'est-ce que je fais": "faire" asking for what is done stands for any verb that is done)
    $general = (Get-LambekLexicon -Language $Request.Language).Dialogue['General']
    $doing = $Reading.Asked -eq 'object' -and $Reading.Roles.Count -eq 0 -and $general -and (ConvertTo-LambekNormalizedText -Text "$($Reading.Verb)") -in @($general['Doing'])
    [pscustomobject]@{
        Doing      = $doing
        All        = $false
        Actions    = @("verb:$($Reading.Verb)")
        Parameters = $Reading.Roles
        Person     = $Reading.Agent
        Name       = $Reading.Name
        Wanted     = $Reading.Asked
        # "what is my name": with "be", the two sides can be told either way round
        Either     = [bool] $Reading.Helper
        Time       = Get-LambekSaidTime -Request $Request
        Day        = Get-LambekSaidDay -Request $Request
    }
}
