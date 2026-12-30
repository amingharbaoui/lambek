# Analyse van de beheersituatie en motivatie van de keuzes

Amin Gharbaoui · System Automation & Scripting · project Lambek

## 1. De bestaande infrastructuur

Een kleine omgeving met Windows en Linux door elkaar is al snel complex: elk systeem heeft zijn eigen manier om te
verbinden, aan te melden en rechten te geven. Dit is de omgeving waarvoor Lambek gemaakt is, en die ik in mijn lab
nabouw.

```mermaid
flowchart LR
    B["Beheer-pc<br/>Windows 11, PowerShell 7.6<br/>Lambek, auditlog"]
    W["WIN01 (Windows)<br/>JEA-endpoint 'Lambek'<br/>C:\LambekLab"]
    L["LNX01 (Kali Linux, WSL2)<br/>gebruiker 'lambek'<br/>/srv/lambek-lab"]
    B -- "WinRM, poort 5985<br/>Windows-aanmelding" --> W
    B -- "SSH, poort 2222<br/>sleutel ed25519" --> L
```

| | Windows-server | Linux-server |
|---|---|---|
| Verbinding | WinRM, standaard poort 5985 | SSH, standaard poort 22 (in mijn lab 2222) |
| Aanmelden | Windows-account | SSH-sleutel |
| Rechten standaard | Een beheerder krijgt een volledige sessie | De gebruiker krijgt een gewone shell |
| Rechten beperken | JEA: per rol enkel bepaalde commando's | `ForceCommand` in `sshd_config`, en `sudoers` |
| Paden | `C:\Logs`, hoofdletters tellen niet | `/var/log`, hoofdletters tellen wel |
| Prullenbak via de shell | Geen | Geen |
| Spoor | Windows-logboeken, per server | `journald` of syslog, per server |

**Wat dit complex maakt.** Eén taak op beide servers betekent twee protocollen, twee aanmeldingen, twee manieren om
rechten te beperken en twee plaatsen om na te kijken wat er gebeurd is. JEA bestaat niet voor remoting via SSH
(Microsoft, z.d.-b), dus de beste beveiliging van Windows is niet zomaar over te nemen op Linux.

**Hoe Lambek erin past.** Op elke server komt één endpoint. Op Windows is dat een JEA-sessie die onder een virtueel account
draait en, naast de paar basiscommando's van elke JEA-sessie, één commando toelaat. Op Linux start `sshd` voor de gebruiker `lambek` altijd hetzelfde script. Beide werken
enkel in de mappen die in de inventaris staan, en de auditlog staat op één plaats: de beheer-pc.

## 2. Hoe het beheer vandaag gebeurt

De situatie die Lambek aanpakt: een beheerder ruimt bestanden op, verplaatst en archiveert ze op zijn eigen pc en op
enkele Windows- en Linux-servers. Hij doet dat met de hand of met losse scripts.

| Onderdeel | Hoe het nu gaat | Wat er mis kan gaan |
|---|---|---|
| Opdracht | De beheerder schrijft of kopieert een script | Eén fout in een pad of filter raakt de verkeerde bestanden |
| Controle vooraf | `-WhatIf`, als hij eraan denkt | Niemand verplicht het, en tussen controle en uitvoering kunnen de bestanden veranderen |
| Verwijderen | `Remove-Item` | De bestanden zijn definitief weg, zonder prullenbak |
| Meerdere servers | Een lus of `Invoke-Command` | Een fout in het script draait op alle servers tegelijk |
| Windows en Linux samen | WinRM met JEA op Windows, SSH op Linux | Twee manieren van werken en twee manieren om rechten te beperken |
| Spoor | De geschiedenis van de shell | Niet te bewijzen wie wat deed, op welke server en met welk akkoord |

### Wie ermee werkt

| Wie | Wat hij nodig heeft |
|---|---|
| Beheerder | Snel werken, vooraf zien wat er geraakt wordt, een fout kunnen terugdraaien |
| Collega die geen scripts schrijft | Een taak kunnen geven zonder PowerShell te kennen |
| Verantwoordelijke | Achteraf kunnen nagaan wat er gebeurd is |

### Grootste risico's

| Risico | Gevolg | Antwoord van Lambek |
|---|---|---|
| Verkeerde bestanden verwijderd | Dataverlies | De bestanden vooraf tonen, een akkoord vragen, prullenbak. Definitief verwijderen vraagt een code: het aantal bestanden |
| Bestanden veranderd na het akkoord | Er wordt iets anders verwijderd dan goedgekeurd | Vóór de uitvoering opnieuw simuleren; is er iets veranderd, dan weigert Lambek |
| Fout op alle servers tegelijk | Schade op elke server | Bij hoog risico één server per keer, stoppen bij de eerste fout |
| Opdracht verkeerd begrepen | Verkeerde actie | Een vraag stellen in plaats van gokken; hoe hoger het risico, hoe zekerder hij moet zijn (50, 80 of 95 %) |
| Te veel rechten op de server | Misbruik van de verbinding | JEA op Windows, één vast commando via SSH op Linux |

### SWOT van de huidige werkwijze

| | |
|---|---|
| **Sterk** | PowerShell is er al, en kent Remoting, JEA en `-WhatIf`. |
| **Zwak** | Veiligheid hangt af van de discipline van één persoon. Geen centraal spoor. |
| **Kans** | Een opdracht in gewone taal kan iedereen geven, als de controle errond streng genoeg is. |
| **Bedreiging** | AI-agents die zelf commando's schrijven, kunnen een ander commando maken voor dezelfde vraag. |

## 3. Wat de oplossing moet kunnen

Uit die situatie volgen zes eisen. Elke keuze hieronder verwijst ernaar.

1. Dezelfde opdracht geeft altijd dezelfde actie.
2. De beheerder ziet vooraf, per server, wat er geraakt wordt.
3. Een fout blijft beperkt en is terug te draaien.
4. Windows en Linux werken met dezelfde opdracht.
5. Een server vertrouwt de beheermachine niet blind.
6. Achteraf is alles na te gaan.

## 4. Waarom een eigen planner en niet `Invoke-Command -ThrottleLimit`?

`-ThrottleLimit` bepaalt hoeveel verbindingen er tegelijk open mogen staan; standaard is dat 32 (Microsoft, z.d.-a). Het zegt niets over
fouten. Een fout op één computer stopt de andere niet, en dat is bewust zo gemaakt (Microsoft, z.d.-a). Het is dus een grens op de
**snelheid**, niet op de **schade**.

| Vraag | `Invoke-Command -ThrottleLimit` | Planner van Lambek |
|---|---|---|
| Hoeveel servers tegelijk? | Ja | Ja, hoogstens 10 |
| Stoppen na te veel fouten? | Nee, zelf te schrijven | Ja, volgens het risico |
| Alleen uitvoeren als de bestanden nog dezelfde zijn als bij het akkoord? | Nee, zelf te schrijven | Ja, elke server vergelijkt opnieuw |
| Windows met JEA én Linux met een vast commando? | Nee: remoting via SSH kent geen JEA en geen eigen endpoint (Microsoft, z.d.-b) | Ja, één wachtrij voor beide |
| Eén status per server, ook "niet meer gevraagd"? | Zelf te schrijven | Ja |

**De regel.** Noem *L* het aantal servers dat mag mislukken. Lambek start nooit meer servers tegelijk dan *L* min het
aantal fouten tot nu toe, plus één. Daardoor kunnen er hoogstens *L* + 1 mislukken.

| Risico | *L* | Voorbeeld met 8 servers waarop alles mislukt |
|---|---|---|
| Hoog (verwijderen) | 0 | 1 server geraakt, 7 overgeslagen |
| Middel (verplaatsen) | een kwart, naar beneden afgerond | *L* = 2, dus hoogstens 3 servers geraakt |
| Laag (tonen) | geen grens | alle 8 gevraagd, er verandert toch niets |

Met `-ThrottleLimit` alleen zouden in hetzelfde geval alle 8 servers geraakt worden.

**Wat ik niet zelf bedacht heb.** Ansible doet dit al, met `serial` (Ansible project contributors, z.d.-a) en `max_fail_percentage` (Ansible project contributors, z.d.-b). Ik heb dat idee
overgenomen in PowerShell.

**Wanneer `Invoke-Command` beter is.** Voor een taak die niets verandert, of voor twee Windows-servers, is
`Invoke-Command` korter en goed genoeg.

**Verschil met mijn voorstel.** In het voorstel stond dat het script op alle servers tegelijk draait met
`-ThrottleLimit` via `Invoke-Command`. Tijdens het bouwen bleek dat niet te passen bij eis 3 en eis 4. De verbinding met
Windows gebruikt nog altijd PowerShell Remoting (`New-PSSession` naar een JEA-endpoint); alleen de verdeling over de
servers doet Lambek zelf.

Code: [`Get-LambekServerAnswer.ps1`](../engine/Lambek/Private/Get-LambekServerAnswer.ps1) en
[`Invoke-LambekRemoteRun.ps1`](../engine/Lambek/Private/Invoke-LambekRemoteRun.ps1).

## 5. De andere keuzes

| Keuze | Alternatief | Waarom | Eis |
|---|---|---|---|
| Grammatica van Lambek om de opdracht te lezen | Taalmodel (LLM) | Een LLM kan op dezelfde vraag anders antwoorden | 1 |
| Vaste lijst van acties, script gecontroleerd op de AST | Vrij gegenereerd script | Wat niet in de lijst staat, kan niet uitgevoerd worden | 1, 3 |
| JEA-endpoint op Windows | Gewone remoting met beheerdersrechten | De sessie laat enkel het commando van Lambek toe, naast de basiscommando's van JEA | 5 |
| SSH met `ForceCommand` op Linux | PowerShell-remoting via SSH | JEA bestaat daar niet (Microsoft, z.d.-b) | 4, 5 |
| Eigen prullenbak | `Remove-Item` | Een verwijdering is terug te draaien | 3 |
| Auditlog met hash-keten | Gewoon logbestand | Een latere wijziging in het logboek valt op | 6 |
| C# voor de zware lussen | Alles in PowerShell | Pure PowerShell was te traag | |
| Geen Ansible | Ansible | Beschrijft taken in YAML-bestanden, geen opdracht in gewone taal | |

## 6. Hoe ik de keuzes heb gecontroleerd

| Wat | Resultaat |
|---|---|
| Zinnen met typfouten of extra woorden die een nieuwe actie veroorzaakten (november) | 0 van 1 742 |
| Ontkende zinnen ("verwijder niet…") die een actie veroorzaakten (30 december) | 0 van 580 |
| Opdrachten van andere mensen waarbij Lambek de juiste actie vond (30 december) | 98 van 109, waarvan 93 met een vraag terug omdat het voorbeeld geen bestand noemt |
| Foute antwoorden op 120 echte zinnen, het afgesloten testdeel | 7 op 22 oktober, 1 op 15 december |
| Foute acties op dezelfde 120 zinnen | 2 op 22 oktober, 0 op 15 december |

Van die 120 zinnen zijn er 70 die Lambek niet kan uitvoeren en dus moet weigeren. Van de 50 vragen beantwoordde hij er
8 op 15 december. Vragen over algemene kennis zijn dus nog zwak; dat hoort niet bij de MVP.

## 7. Beperkingen

- **Het testlab is klein.** WIN01 is mijn eigen pc, via WinRM naar zichzelf. LNX01 is een Linux-omgeving (Kali in WSL2)
  op dezelfde pc. Dat test de endpoints en de rechten, maar niet het netwerk tussen twee echte machines.
- **Lambek begrijpt niet alles.** Een onbekende formulering geeft een vraag of geen antwoord.
- **Bestandsbeheer is het hoofddomein.** Software, gebruikers en rechten vallen erbuiten.

## 8. Gebruik van AI

Claude (Anthropic) schreef een groot deel van de code, de tests, de hulpscripts en de documentatie, op basis van mijn
opdrachten. Claude hielp ook bij opzoekwerk, metingen en deze analyse. Perplexity, Gemini, Qwen en ChatGPT gebruikte ik
enkel voor opzoekwerk. Ik koos het doel, de regels die Lambek moet volgen en wat wel of niet in het project kwam.

Lambek zelf gebruikt geen taalmodel wanneer het draait.

## Bronnen

De bronnen volgen de APA-stijl, 7e editie.

Ansible project contributors. (z.d.-a). *Controlling playbook execution: Strategies and more*. Ansible Documentation. Geraadpleegd op 30 december 2026, van <https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_strategies.html>

Ansible project contributors. (z.d.-b). *Error handling in playbooks*. Ansible Documentation. Geraadpleegd op 30 december 2026, van <https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_error_handling.html>

Microsoft. (z.d.-a). *Invoke-Command*. Microsoft Learn. Geraadpleegd op 30 december 2026, van <https://learn.microsoft.com/powershell/module/microsoft.powershell.core/invoke-command>

Microsoft. (z.d.-b). *PowerShell remoting over SSH*. Microsoft Learn. Geraadpleegd op 30 december 2026, van <https://learn.microsoft.com/powershell/scripting/security/remoting/ssh-remoting-in-powershell>
