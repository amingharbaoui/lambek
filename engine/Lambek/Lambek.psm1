#Requires -Version 7.6
Set-StrictMode -Version Latest

# Where Lambek keeps what it learns and logs: LAMBEK_DATA when set (tests, a portable copy), else the local app data
$dataFolder = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Lambek'
if ($env:LAMBEK_DATA) { $dataFolder = $env:LAMBEK_DATA }

# The hot loops (chart, logic, distances, memory) in C#.
# Built by build.ps1 -Task Build into bin, with the hash of the sources it was built from: loaded as it is when that hash is
# still the hash of the sources. Else compiled once here, then loaded from the data folder; that file name holds the hash of the
# sources and the PowerShell version, so a change compiles them again
if (-not ('LambekDictionary' -as [type])) {
    $sources = @(Get-ChildItem -Path "$PSScriptRoot/Native" -Filter '*.cs' | Sort-Object Name | ForEach-Object FullName)
    $text = ($sources | ForEach-Object { [IO.File]::ReadAllText($_) }) -join "`n"
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))).Substring(0, 16)
    $built = Join-Path $PSScriptRoot 'bin/Lambek.Native.dll'
    $builtFrom = Join-Path $PSScriptRoot 'bin/Lambek.Native.sources'
    $assembly = Join-Path $dataFolder "native/Lambek-$hash-$($PSVersionTable.PSVersion).dll"
    if ((Test-Path -LiteralPath $built -PathType Leaf) -and (Test-Path -LiteralPath $builtFrom -PathType Leaf) -and
        [IO.File]::ReadAllText($builtFrom).Trim() -eq $hash) {
        $assembly = $built
    }
    elseif (-not (Test-Path -LiteralPath $assembly -PathType Leaf)) {
        try {
            New-Item -ItemType Directory -Path (Split-Path -Path $assembly -Parent) -Force | Out-Null
            # Written under another name first, so two sessions starting together never load half a file
            $temporary = $assembly -replace '\.dll$', ".$PID.dll"
            Add-Type -Path $sources -OutputAssembly $temporary
            Move-Item -LiteralPath $temporary -Destination $assembly -Force
        }
        catch {
            Write-Verbose "The compiled code could not be kept: $($_.Exception.Message)"
        }
    }
    # Read into memory, never opened from its file: a session that loaded Lambek never keeps the file locked, and
    # building it again ("./build.ps1" in the same window, or with the app running) can replace it. Loaded once a session
    if ($null -ne ('LambekRational' -as [type])) { Write-Verbose 'The compiled code is already loaded in this session.' }
    elseif (Test-Path -LiteralPath $assembly -PathType Leaf) { [void] [System.Reflection.Assembly]::Load([IO.File]::ReadAllBytes($assembly)) }
    else { Add-Type -Path $sources }
}

# The patterns of the readers are many (every rule of entity, of phrase, of clause): kept compiled, not compiled again
# each time a sentence is read (the default keeps only the last 15)
if ([System.Text.RegularExpressions.Regex]::CacheSize -lt 2048) { [System.Text.RegularExpressions.Regex]::CacheSize = 2048 }

# Load functions
$privateFiles = @(Get-ChildItem -Path "$PSScriptRoot/Private" -Filter '*.ps1')
$publicFiles = @(Get-ChildItem -Path "$PSScriptRoot/Public" -Filter '*.ps1')

# A file left over from an older version (a copy over the folder keeps removed files) would replace a function
$defined = @{}
foreach ($file in $privateFiles + $publicFiles) {
    foreach ($found in [regex]::Matches([IO.File]::ReadAllText($file.FullName), '(?m)^function\s+([\w-]+)')) {
        $name = $found.Groups[1].Value
        if ($defined.ContainsKey($name)) {
            throw "$name is in both $($defined[$name]) and $($file.Name): one of them is left from an older version of Lambek. Remove it."
        }
        $defined[$name] = $file.Name
    }
}

foreach ($file in $privateFiles + $publicFiles) {
    . $file.FullName
}
# The checker of proofs, apart: it shares no code with the engine, which only calls it
. "$PSScriptRoot/Checker/Test-LambekProof.ps1"

# Module state
$script:Packs = [ordered]@{}
$script:LexiconCache = @{}
$script:ActionIndexCache = @{}
$script:DomainSenseCache = @{}
# The scoring file, read again only when it changes, and the languages Lambek has a file for
$script:ScoringCache = $null
$script:AvailableLanguages = $null
$script:RoundTripCache = @{}
$script:GreetingPattern = $null
# The phrasings said lately, so the same question does not get the same words twice in a row
$script:SpeechRecent = @{}
$script:SpeechTurn = 0
# How many answers were said by the composer (ConvertTo-LambekSpeech) and read back: counted by the message benchmark
$script:SpeechSaid = 0
# The router of acts and the small words it reads, built on first use (Get-LambekRoute)
$script:Router = $null
$script:SmallWords = $null
# The learned forms models of words, by language, loaded on first use (Get-LambekFormModel)
$script:FormModels = $null
# Where the readers of sentences learn what a word may be: the learned forms (forms) or the dictionaries (dictionary)
$script:WordSource = 'forms'
# What one message reads several times (the same sentence, the same words) is read once, until the next message
$script:ReadCache = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::Ordinal)
$script:PlanDepth = 0
# The last question about the world answered in the chat a message comes from (Invoke-LambekHostRequest)
$script:LastWorld = $null
# The message being planned as it was typed, before any repair (New-LambekPlan, Get-LambekSpellingCandidate)
$script:Typed = $null
$script:ClauseVerbs = $null
$script:PartTypes = $null
# The dictionaries asked for, once loaded
$script:Dictionaries = @{}
$script:AuditPath = Join-Path $dataFolder 'audit.jsonl'
$script:HostState = @{ Plans = [ordered]@{}; Simulations = @{}; Approvals = @{} }
$script:ProgressHandler = $null
$script:HostRequestId = $null
$script:HostWriter = $null
$script:LanguageHint = $null
# The folder a server gives a step that names none, while its clause is read again with it (Get-LambekFolderDoubt)
$script:GivenFolder = $null
# Tu or vous, as the user last said it in the chat of the message being answered
$script:ChatRegister = $null
$script:GuardWords = $null
# The language each chat is in, as a belief over the languages (a filter over the turns)
$script:LanguageBelief = $null
$script:Incognito = $false
# (a sentence being written on the page of the memory)
$script:NoteWritten = $false
$script:Told = $null
# The blackboard: every thing told, here or in the journal, once, with its status, source, day and key
$script:Board = $null
# What was told in every conversation: one line each, never changed afterwards
$script:ToldPath = Join-Path $dataFolder 'told.jsonl'
$script:ToldJournal = $null
$script:ToldDoubt = 0
# What the last answer of each conversation rested on, for "pourquoi ?"
$script:LastProofs = $null
$script:Derivations = $null
# Whether the last request read forgot a thing told (Resolve-LambekForget), for the request read without the words around it
$script:ForgotNow = $false
# Whether this message forgot something told: the app then keeps no plan of it (Clear-LambekForgottenTrace)
$script:ForgotTold = $false
# What Lambek knows of the world (Data/Knowledge, read from Wikidata), loaded on first use, and the genders of the
# names it says
$script:FactBase = $null
# The names of the properties read in Wikidata, by language (Get-LambekPropertyName)
$script:PropertyNames = $null
# The words of the questions about the world, by language, and the world they are asked of
$script:QuestionReaders = @{}
$script:AskedWorld = $null
$script:WorldUnread = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
# What Lambek asked Wikidata itself, with the day (Get-LambekWorldOnline), and its settings (Online: whether it may ask).
# A bench reads only the answers frozen beside it (WorldCache) and never asks
$script:WorldOnlinePath = Join-Path $dataFolder 'wikidata'
$script:SettingsPath = Join-Path $dataFolder 'settings.json'
# The folders of this computer the user let Lambek work in (Grant-LambekAccess)
$script:AccessPath = Join-Path $dataFolder 'access.json'
$script:WorldCache = $null
$script:CourtesyPatterns = $null
$script:FactGenders = $null
# The words of condition ("si", "if") and of the questions read before the grammar ("combien", "pourquoi ?")
$script:ConditionWords = $null
$script:ToldQuestionWords = $null
# What was told of a problem in each conversation, and the words that make a message one
$script:ProblemStores = $null
$script:ProblemTrigger = $null
# The shapes of general rules in each language, the base forms of their words, and the sentences told read as them
$script:CategoryWords = $null
$script:LogicWords = $null
$script:NumberWordsOf = $null
$script:DialogueWords = $null
$script:PlainForms = $null
# The word for the one spoken to having something, by language, lemma, gender and number (Select-LambekOtherOwner)
$script:OtherOwners = $null
$script:CategorySupport = $null
$script:CategoryResolving = $false
$script:CategoryMessage = $null
$script:CategoryLemmas = $null
$script:CategoryReadings = $null
# The words that put one sentence inside another in each language ("si", "croire", "que")
$script:CategoryEmbeddingWords = $null
# The verbs a language says it has understood with (Get-LambekGraspingVerb)
$script:GraspingVerbs = $null
# The words of time in each language ("avant", "hier")
$script:TimeWords = $null
# The words that compare in each language, and those that may open a comparison or a time (Test-LambekComparisonSaid)
$script:ComparisonWords = $null
$script:ComparisonOpeners = $null
# How many meanings of a word the dictionary is asked about, and how far up its kinds are followed
$script:CategoryCircleSenses = 6
$script:CategoryCircleHops = 12
# How far up a kind may be from another for a correction to leave the first told ("en fait Tom est un animal" keeps
# "Tom est un chien": two steps up; a "chat" is no "groupe", five steps up)
$script:CategoryCorrectionHops = 4
$script:CategoryCircles = $null
# The question Lambek asked in each conversation when it could not conclude, waiting for its answer
$script:CategoryPending = $null
$script:KnowledgeRules = $null
# How each language sounds, the fusion of the satellites that choose how an answer is said, and the frame said last
# in each conversation
$script:Fluency = $null
# How often each word is written in the texts Lambek read, to tell which word a slip was meant as
$script:WordCounts = $null
# The facts of the world read for the message being answered (the host says them with the answer)
$script:WorldReads = $null
# The letters each language writes, from its word counts (accents tell languages apart)
$script:Alphabets = $null
# How often each language writes its words, bare (Get-LambekWrittenWord), loaded once
$script:WrittenWords = $null
# Whether the files of the first message are being read in the background (Start-LambekLoading)
$script:LoadingBegun = $false
# The small words each language writes, learned from its treebanks (Get-LambekLearnedSmallWord), loaded once
$script:LearnedSmallWords = $null
# The contraries of each language, learned (Data/Forms/<language>.antonyms), loaded once
$script:LearnedAntonyms = $null
# Whether each language leaves out the one a sentence is about, learned (Data/Forms/<language>.subject), loaded once
$script:LearnedSubject = $null
# The word each language that leaves the subject out says the speaker and the one spoken to with as a subject, learned
# from its treebanks ("yo", "io"), found once
$script:DroppedSpeaker = $null
$script:SpeechFusion = $null
$script:SpeechFrames = $null
$script:SpeechReadings = $null
$script:SpeechCapture = $null
# How much likelier (log10) the reading of a sentence with one form of a slip must be than with any other, to choose it
$script:SlipMargin = 1.0
# A woman, a man, a person or a thing, by noun (WordNet)
$script:NounKinds = $null
$script:Now = $null
$script:KeyNeighbors = $null
# Read from the machine once, and the folder names they give
$script:SystemVocabulary = $null
$script:KnownFolderCache = $null
$script:KnownExtensions = $null
$script:EntityRules = $null
$script:NumberWords = $null

$script:TextExtensions = @('txt', 'md', 'csv', 'tsv', 'log', 'json', 'xml', 'yml', 'yaml', 'ini', 'cfg', 'conf', 'toml', 'ps1', 'psm1', 'psd1', 'js', 'jsx', 'ts', 'tsx', 'py', 'cs', 'rs', 'java', 'html', 'css', 'sql', 'sh', 'bat', 'cmd')

# MCP client: modern protocol first, legacy handshake as a fallback
$script:Mcp = @{
    Servers    = [ordered]@{}
    ConfigPath = Join-Path $dataFolder 'mcp.json'
    CachePath  = Join-Path $dataFolder 'mcp-tools.json'
}
# The packs the user wrote (Import-LambekUserPack): the folder they are in, what was found there, the
# files of the packs that came with Lambek they replace, and the files as they were, to read them again only when one changed
$script:UserPacks = @{
    Path     = Join-Path $dataFolder 'packs'
    Found    = @()
    Replaced = @{}
    Stamp    = ''
}
# The servers Lambek may work on besides this machine (phase 2): read again at each use, so a change to the file counts at once
$script:Inventory = @{
    Path = Join-Path $dataFolder 'servers.psd1'
}
# The words each language has for a server (Find-LambekServerTarget), found once
$script:ServerWords = $null
$script:MachineWords = $null
$script:ReadingTargets = $false
# Words taught by the user
$script:LearnedPath = Join-Path $dataFolder 'words.json'
$script:LearnedWords = $null
# Turns of phrase learned from the user's rephrasings
$script:FormsPath = Join-Path $dataFolder 'forms.json'
$script:Forms = $null

# What happened to past plans: the adaptation learns from it
$script:HistoryPath = Join-Path $dataFolder 'history.jsonl'
$script:History = $null

# What Lambek knows and the rules it follows
$script:RulesPath = Join-Path $dataFolder 'rules.dl'
$script:Knowledge = $null

# Deleted files wait here, in their own folder structure, before they are gone for good
$script:TrashPath = Join-Path $dataFolder 'trash'
$script:TrashDays = 30

# The requests the user confirmed, found again by meaning, and the words learned from them
$script:MemoryPath = Join-Path $dataFolder 'memory.jsonl'
$script:Memory = $null
$script:PursuitPath = Join-Path $dataFolder 'pursuit.json'
$script:Pursuit = $null

# The free dictionaries (WordNet, WOLF, Lefff), loaded on first need
$script:DictionaryPath = Join-Path $PSScriptRoot 'Data/Dictionaries'
# The definitions written in the language of their words (<language>.definitions.gz), read once each
$script:OwnDefinitions = @{}
if ($env:LAMBEK_DICTIONARIES) { $script:DictionaryPath = $env:LAMBEK_DICTIONARIES }

# The GPS fusion of the scorers (fitted on the benchmark), and the drift of each scorer learned from the user's runs
$script:Fusion = $null
# How often each source an answer can rest on was right, measured on the benches (Data/trust.json)
$script:SourceTrust = $null
# The words of each emoji, by language (Data/Forms/<language>.emoji)
$script:EmojiTables = @{}
# The nouns that say the act of a verb, by language (Data/Forms/<language>.deverbal.gz)
$script:Deverbal = @{}
# The nouns that name things kept as files and those that do not, by language (Data/Forms/<language>.things.gz)
$script:Things = @{}
# The pronouns each language writes joined to its verbs, as its forms model learned to cut them
$script:JoinedPronouns = @{}
$script:DriftPath = Join-Path $dataFolder 'drift.json'
# What the current conversation believes the user wants (set by the host for each chat)
$script:Belief = $null

$script:McpVersion = '2026-07-28'
$script:McpLegacyVersion = '2025-11-25'
$manifest = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/Lambek.psd1"
$script:McpClientInfo = [ordered]@{ name = 'Lambek'; version = $manifest.ModuleVersion }

# Exports
Export-ModuleMember -Function $publicFiles.BaseName
