$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$port = 7000
$prefix = "http://localhost:$port/"

function Get-ContentType([string]$path) {
  switch ([IO.Path]::GetExtension($path).ToLowerInvariant()) {
    ".html" { "text/html; charset=utf-8" }
    ".js" { "text/javascript; charset=utf-8" }
    ".mjs" { "text/javascript; charset=utf-8" }
    ".css" { "text/css; charset=utf-8" }
    ".json" { "application/json; charset=utf-8" }
    ".svg" { "image/svg+xml" }
    ".png" { "image/png" }
    ".jpg" { "image/jpeg" }
    ".jpeg" { "image/jpeg" }
    ".webp" { "image/webp" }
    ".woff2" { "font/woff2" }
    ".wasm" { "application/wasm" }
    ".gz" { "application/gzip" }
    ".pdf" { "application/pdf" }
    default { "application/octet-stream" }
  }
}

function Test-AppReady {
  try {
    $response = Invoke-WebRequest -Uri $prefix -UseBasicParsing -TimeoutSec 2
    return $response.Content -match "電磁気学演習の採点"
  } catch {
    return $false
  }
}

if (Test-AppReady) {
  Start-Process $prefix
  exit 0
}

$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add($prefix)
try {
  $listener.Start()
} catch {
  Write-Host "ポート $port を使えませんでした。すでに別の画面が動いている場合は、それを閉じてからもう一度「開く」を実行してください。"
  exit 1
}

Start-Process $prefix
Write-Host "採点アプリを開きました。使い終わったら、この窓を閉じてください。"

try {
  while ($listener.IsListening) {
    $context = $listener.GetContext()
    $requestPath = [Uri]::UnescapeDataString($context.Request.Url.AbsolutePath)
    if ($requestPath -eq "/") { $requestPath = "/index.html" }
    $relative = $requestPath.TrimStart("/").Replace("/", [IO.Path]::DirectorySeparatorChar)
    $full = [IO.Path]::GetFullPath((Join-Path $root $relative))
    $rootFull = [IO.Path]::GetFullPath($root).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) {
      $context.Response.StatusCode = 404
      $context.Response.Close()
      continue
    }
    $bytes = [IO.File]::ReadAllBytes($full)
    $context.Response.StatusCode = 200
    $context.Response.ContentType = Get-ContentType $full
    $context.Response.ContentLength64 = $bytes.Length
    $context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $context.Response.Close()
  }
} finally {
  if ($listener.IsListening) { $listener.Stop() }
  $listener.Close()
}
