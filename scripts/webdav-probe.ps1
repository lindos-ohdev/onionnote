# webdav-probe.ps1 — WebDAV read-only server behavior probe
#
# Purpose: validate the server-side assumptions behind WebDavProvider's
# request strategy (recursive PROPFIND fast path vs per-level Depth:1 BFS
# fallback, MOVE-capability inference from Allow header, auth scheme).
#
# Safety: STRICTLY read-only. Only OPTIONS and PROPFIND are sent
# (RFC 4918: PROPFIND must not cause side effects). No PUT / MKCOL / MOVE /
# DELETE / LOCK / COPY are issued, so this script is safe to run against
# production servers and real user accounts.
#
# Usage:
#   powershell -File scripts/webdav-probe.ps1 -Url http://192.168.3.87:8765/ -User test -Password test
#   powershell -File scripts/webdav-probe.ps1 -Url https://dav.example.com/dav/ -User me -Password *** -Insecure
#
# Exit codes: 0 = probe completed (see verdict), 1 = usage/transport error.

[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$Url,
  [string]$User = "",
  [string]$Password = "",
  # Ignore TLS certificate errors (self-signed NAS / dev servers). Process-wide.
  [switch]$Insecure,
  [int]$TimeoutSec = 20
)

$ErrorActionPreference = "Stop"

if ($Insecure) {
  [System.Net.ServicePointManager]::ServerCertificateValidationCallback = { $true }
}

Add-Type -AssemblyName System.Net.Http

$normalizedUrl = $Url
if (-not $normalizedUrl.EndsWith("/")) { $normalizedUrl = $normalizedUrl + "/" }

$handler = New-Object System.Net.Http.HttpClientHandler
$handler.AllowAutoRedirect = $false
$handler.UseProxy = $true
$client = New-Object System.Net.Http.HttpClient($handler)
$client.Timeout = [TimeSpan]::FromSeconds($TimeoutSec)

$authHeader = ""
if ($User -ne "") {
  $pair = "${User}:${Password}"
  $authHeader = "Basic " + [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($pair))
}

$propfindBody = '<?xml version="1.0" encoding="utf-8"?>' +
  '<D:propfind xmlns:D="DAV:">' +
  '<D:prop><D:resourcetype/><D:getetag/><D:getlastmodified/><D:getcontentlength/></D:prop>' +
  '</D:propfind>'

function Send-Probe {
  param([string]$Method, [string]$Depth)
  $req = New-Object System.Net.Http.HttpRequestMessage((New-Object System.Net.Http.HttpMethod($Method)), $script:normalizedUrl)
  if ($authHeader -ne "") { $req.Headers.TryAddWithoutValidation("Authorization", $authHeader) | Out-Null }
  if ($Depth -ne "") { $req.Headers.TryAddWithoutValidation("Depth", $Depth) | Out-Null }
  if ($Method -eq "PROPFIND") {
    $req.Content = New-Object System.Net.Http.StringContent($script:propfindBody, [System.Text.Encoding]::UTF8, "application/xml")
  }
  try {
    $resp = $client.SendAsync($req).GetAwaiter().GetResult()
    $status = [int]$resp.StatusCode
    $dav = ""
    $allow = ""
    if ($resp.Headers.Contains("DAV")) { $dav = ($resp.Headers.GetValues("DAV") -join ", ") }
    if ($null -ne $resp.Content -and $resp.Content.Headers.Contains("Allow")) { $allow = ($resp.Content.Headers.GetValues("Allow") -join ", ") }
    $bodyLen = 0
    $bodySnippet = ""
    if ($status -lt 200 -or $status -ge 300) {
      $body = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
      $bodyLen = $body.Length
      if ($body.Length -gt 160) { $bodySnippet = $body.Substring(0, 160) + "..." } else { $bodySnippet = $body }
    } else {
      $bodyLen = -1
    }
    $resp.Dispose()
    return @{ Status = $status; Dav = $dav; Allow = $allow; BodyLen = $bodyLen; Snippet = ($bodySnippet -replace "\s+", " ").Trim() }
  }
  catch [System.Net.Http.HttpRequestException] {
    return @{ Status = -1; Dav = ""; Allow = ""; BodyLen = 0; Snippet = ("transport error: " + $_.Exception.Message) }
  }
  catch [System.Threading.Tasks.TaskCanceledException] {
    return @{ Status = -2; Dav = ""; Allow = ""; BodyLen = 0; Snippet = "timeout after ${TimeoutSec}s" }
  }
}

Write-Output "=== WebDAV read-only probe (OPTIONS + PROPFIND only, no writes) ==="
Write-Output "Target : $normalizedUrl"
if ($authHeader -ne "") { Write-Output "Auth   : Basic (user provided)" } else { Write-Output "Auth   : none (anonymous)" }
Write-Output ""

$options = Send-Probe -Method "OPTIONS" -Depth ""
$d0 = Send-Probe -Method "PROPFIND" -Depth "0"
$d1 = Send-Probe -Method "PROPFIND" -Depth "1"
$dinf = Send-Probe -Method "PROPFIND" -Depth "infinity"

function Format-Result {
  param([string]$Label, $Result)
  $line = "{0,-16} -> {1}" -f $Label, $Result.Status
  if ($Result.Snippet -ne "") { $line += "  | " + $Result.Snippet }
  return $line
}

Write-Output (Format-Result "OPTIONS" $options)
Write-Output ("{0,-16}    DAV: {1}   Allow: {2}" -f "", $options.Dav, $options.Allow)
Write-Output (Format-Result "PROPFIND Depth:0" $d0)
Write-Output (Format-Result "PROPFIND Depth:1" $d1)
Write-Output (Format-Result "PROPFIND Depth:inf" $dinf)
Write-Output ""

$exitCode = 0
if ($options.Status -eq 401 -or $d0.Status -eq 401 -or $d1.Status -eq 401 -or $dinf.Status -eq 401) {
  Write-Output "[VERDICT] 401 Unauthorized: check -User/-Password (or the server requires digest/other scheme)."
  $exitCode = 0
}
if ($dinf.Status -eq 207 -or $dinf.Status -eq 200) {
  Write-Output "[VERDICT] Depth:infinity PROPFIND supported ($($dinf.Status)): app will use the recursive-listing fast path (WebDavProvider.propfindRecursive)."
} elseif ($dinf.Status -gt 0) {
  Write-Output "[VERDICT] Server rejects Depth:infinity with HTTP $($dinf.Status): app will fall back to per-level Depth:1 BFS listing (WebDavProvider fix #3 path)."
} else {
  Write-Output "[VERDICT] Probe could not complete: $($dinf.Snippet)"
  $exitCode = 1
}
if ($options.Allow -ne "" -and $options.Allow -notmatch "MOVE") {
  Write-Output "[NOTE]    Allow header lacks MOVE: soft-delete to .trash/ will surface as UNSUPPORTED on this server."
}
if ($d0.Status -eq 207 -and $d1.Status -eq 207 -and ($dinf.Status -eq 207 -or $dinf.Status -eq 200)) {
  Write-Output "[SUMMARY] All probes OK (OPTIONS $($options.Status), D0/D1/Dinf 207): fully compatible target."
}

exit $exitCode
