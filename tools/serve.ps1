# Минимальный статический сервер для локального просмотра лендинга.
# Запуск: powershell -NoProfile -ExecutionPolicy Bypass -File tools/serve.ps1
# Требуется только Windows PowerShell 5.1 и .NET. Node/Python не нужны.

param(
  [int]$Port = 5500
)

$ErrorActionPreference = 'Stop'
$root = [System.IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))

$mime = @{
  '.html' = 'text/html; charset=utf-8'
  '.css'  = 'text/css; charset=utf-8'
  '.js'   = 'text/javascript; charset=utf-8'
  '.svg'  = 'image/svg+xml'
  '.png'  = 'image/png'
  '.jpg'  = 'image/jpeg'
  '.ico'  = 'image/x-icon'
  '.json' = 'application/json; charset=utf-8'
  '.woff2' = 'font/woff2'
  '.txt'  = 'text/plain; charset=utf-8'
  '.md'   = 'text/plain; charset=utf-8'
}

function Send-Response {
  param(
    [System.IO.Stream]$Stream,
    [int]$Status,
    [string]$StatusText,
    [string]$ContentType,
    [byte[]]$Body
  )

  $header = "HTTP/1.1 $Status $StatusText`r`n" +
            "Content-Type: $ContentType`r`n" +
            "Content-Length: $($Body.Length)`r`n" +
            "Cache-Control: no-store`r`n" +
            "X-Content-Type-Options: nosniff`r`n" +
            "Connection: close`r`n`r`n"

  $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($header)
  $Stream.Write($headerBytes, 0, $headerBytes.Length)
  if ($Body.Length -gt 0) {
    $Stream.Write($Body, 0, $Body.Length)
  }
  $Stream.Flush()
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
Write-Host "Шестерёнка: http://localhost:$Port (корень: $root)"
Write-Host "Остановить: Ctrl+C"

while ($true) {
  $client = $listener.AcceptTcpClient()
  try {
    $client.ReceiveTimeout = 5000
    $stream = $client.GetStream()
    $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::ASCII)

    $requestLine = $reader.ReadLine()
    if ([string]::IsNullOrWhiteSpace($requestLine)) { continue }

    # Дочитываем заголовки, тело запроса нам не нужно.
    while ($true) {
      $line = $reader.ReadLine()
      if ([string]::IsNullOrEmpty($line)) { break }
    }

    $parts = $requestLine.Split(' ')
    if ($parts.Length -lt 2) {
      Send-Response $stream 400 'Bad Request' 'text/plain; charset=utf-8' ([System.Text.Encoding]::UTF8.GetBytes('Bad request'))
      continue
    }

    $urlPath = $parts[1]
    $queryIndex = $urlPath.IndexOf('?')
    if ($queryIndex -ge 0) {
      $urlPath = $urlPath.Substring(0, $queryIndex)
    }
    $urlPath = [System.Uri]::UnescapeDataString($urlPath)

    if ($urlPath -eq '/' -or $urlPath -eq '') {
      $urlPath = '/index.html'
    }
    if ($urlPath.EndsWith('/')) {
      $urlPath += 'index.html'
    }

    $relative = $urlPath.TrimStart('/').Replace('/', [System.IO.Path]::DirectorySeparatorChar)
    $full = [System.IO.Path]::GetFullPath((Join-Path $root $relative))

    $rootWithSeparator = $root.TrimEnd([System.IO.Path]::DirectorySeparatorChar) + [System.IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($rootWithSeparator, [System.StringComparison]::OrdinalIgnoreCase)) {
      Send-Response $stream 403 'Forbidden' 'text/plain; charset=utf-8' ([System.Text.Encoding]::UTF8.GetBytes('Forbidden'))
      continue
    }

    if (Test-Path -LiteralPath $full -PathType Leaf) {
      $ext = [System.IO.Path]::GetExtension($full).ToLowerInvariant()
      $type = 'application/octet-stream'
      if ($mime.ContainsKey($ext)) { $type = $mime[$ext] }
      $bytes = [System.IO.File]::ReadAllBytes($full)
      Send-Response $stream 200 'OK' $type $bytes
      Write-Host "200 $urlPath"
    } else {
      $body = [System.Text.Encoding]::UTF8.GetBytes('404 — файл не найден')
      Send-Response $stream 404 'Not Found' 'text/plain; charset=utf-8' $body
      Write-Host "404 $urlPath"
    }
  } catch {
    Write-Host "Ошибка запроса: $($_.Exception.Message)"
  } finally {
    $client.Close()
  }
}