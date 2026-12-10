# The only thing the Lambek user may run on a Linux server: sshd starts it for every connection of that user
# (ForceCommand), whatever command the client asked for. It reads one request from standard input and writes the
# answer of the endpoint on standard output. Installed by tools/Install-LambekEndpoint.ps1.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module LambekEndpoint
$request = [Console]::In.ReadToEnd()
if ($request.Trim().Length -lt 2) {
    # Someone signed in without a request (by hand, for example): there is nothing to do here
    [Console]::Error.WriteLine('This account only answers Lambek requests.')
    exit 1
}
Invoke-LambekEndpoint -Request $request
