# Самопроверка лендинга «Шестерёнка».
# Проверяет структуру HTML, ссылки, доступность разметки, CSP,
# целостность CSS/JS и контраст ключевых пар цветов.
# Запуск: powershell -NoProfile -ExecutionPolicy Bypass -File tools/selfcheck.ps1
# Код возврата 1 — есть ошибки, 0 — всё хорошо.

$ErrorActionPreference = 'Stop'

$root = [System.IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
$script:errors = New-Object 'System.Collections.Generic.List[string]'
$script:warnings = New-Object 'System.Collections.Generic.List[string]'
$script:passCount = 0

function Add-Pass([string]$message) {
  $script:passCount++
}

function Add-Error([string]$message) {
  $script:errors.Add($message)
}

function Add-Warn([string]$message) {
  $script:warnings.Add($message)
}

function Read-Utf8([string]$path) {
  return [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
}

function Get-Luminance([string]$hex) {
  $hex = $hex.TrimStart('#')
  $r = [Convert]::ToInt32($hex.Substring(0, 2), 16) / 255.0
  $g = [Convert]::ToInt32($hex.Substring(2, 2), 16) / 255.0
  $b = [Convert]::ToInt32($hex.Substring(4, 2), 16) / 255.0

  if ($r -le 0.03928) { $rl = $r / 12.92 } else { $rl = [Math]::Pow(($r + 0.055) / 1.055, 2.4) }
  if ($g -le 0.03928) { $gl = $g / 12.92 } else { $gl = [Math]::Pow(($g + 0.055) / 1.055, 2.4) }
  if ($b -le 0.03928) { $bl = $b / 12.92 } else { $bl = [Math]::Pow(($b + 0.055) / 1.055, 2.4) }

  return 0.2126 * $rl + 0.7152 * $gl + 0.0722 * $bl
}

function Get-Contrast([string]$fg, [string]$bg) {
  $l1 = Get-Luminance $fg
  $l2 = Get-Luminance $bg
  if ($l1 -lt $l2) {
    $tmp = $l1
    $l1 = $l2
    $l2 = $tmp
  }
  return ($l1 + 0.05) / ($l2 + 0.05)
}

# ---------------------------------------------------------------------------
# 1. Обязательные файлы
# ---------------------------------------------------------------------------

$requiredFiles = @(
  'index.html',
  'price.html',
  'sitemap.html',
  '404.html',
  'privacy.html',
  'sitemap.xml',
  'robots.txt',
  'CLAUDE.md',
  'assets/css/style.css',
  'assets/js/main.js',
  'assets/img/gear-blueprint.svg',
  'assets/img/favicon.svg',
  'tools/serve.ps1',
  '.claude/launch.json',
  'content/README.md',
  'content/prices.md',
  'content/contacts.md',
  'content/faq.md'
)

foreach ($file in $requiredFiles) {
  if (Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf) {
    Add-Pass "Файл на месте: $file"
  } else {
    Add-Error "Не найден обязательный файл: $file"
  }
}

# ---------------------------------------------------------------------------
# 2. HTML
# ---------------------------------------------------------------------------

$containerTags = @(
  'div', 'section', 'header', 'footer', 'nav', 'main', 'ul', 'ol', 'li',
  'form', 'label', 'figure', 'blockquote', 'figcaption', 'details', 'summary',
  'button', 'a', 'p', 'h1', 'h2', 'h3', 'dl', 'dt', 'dd', 'span',
  'svg', 'symbol', 'g', 'defs', 'text', 'textPath'
)

function Test-HtmlFile([string]$path) {
  $file = Split-Path -Leaf $path
  $html = Read-Utf8 $path
  $prefix = "${file}: "

  if ($html -match '(?i)^\s*<!DOCTYPE html>') { Add-Pass "${prefix}есть DOCTYPE" } else { Add-Error "${prefix}нет <!DOCTYPE html>" }
  if ($html -match '<html[^>]*\blang="ru"') { Add-Pass "${prefix}язык страницы указан" } else { Add-Error "${prefix}нет lang=`"ru`" у <html>" }
  if ($html -match '<meta[^>]*charset="utf-8"') { Add-Pass "${prefix}кодировка указана" } else { Add-Error "${prefix}нет meta charset" }
  if ($html -match '<meta[^>]*name="viewport"') { Add-Pass "${prefix}viewport задан" } else { Add-Error "${prefix}нет meta viewport" }

  # Заголовок и описание
  $titleMatch = [regex]::Match($html, '(?is)<title>(.*?)</title>')
  if ($titleMatch.Success) {
    $title = $titleMatch.Groups[1].Value.Trim()
    if ($title.Length -ge 15 -and $title.Length -le 80) {
      Add-Pass "${prefix}title корректной длины ($($title.Length) символов)"
    } else {
      Add-Error "${prefix}title длиной $($title.Length) символов — нужно 15–80"
    }
  } else {
    Add-Error "${prefix}нет <title>"
  }

  $descMatch = [regex]::Match($html, '<meta[^>]*name="description"[^>]*content="([^"]+)"')
  if ($descMatch.Success -and $descMatch.Groups[1].Value.Length -ge 60) {
    Add-Pass "${prefix}meta description заполнен"
  } else {
    Add-Error "${prefix}meta description отсутствует или короче 60 символов"
  }

  # CSP
  $cspMatch = [regex]::Match($html, '<meta[^>]*http-equiv="Content-Security-Policy"[^>]*content="([^"]+)"')
  if (-not $cspMatch.Success) {
    Add-Error "${prefix}нет Content-Security-Policy"
  } else {
    $csp = $cspMatch.Groups[1].Value
    if ($csp -notmatch "default-src 'self'") { Add-Error "${prefix}CSP без default-src 'self'" } else { Add-Pass "${prefix}CSP: default-src ограничен" }
    if ($csp -notmatch "script-src 'self'") { Add-Error "${prefix}CSP без script-src 'self'" } else { Add-Pass "${prefix}CSP: только внешний script-src" }
    if ($csp -match 'unsafe-inline|unsafe-eval') { Add-Error "${prefix}CSP разрешает unsafe-inline/unsafe-eval" } else { Add-Pass "${prefix}CSP: unsafe-* запрещены" }
  }

  # Никаких inline-скриптов и стилей
  $inlineScripts = [regex]::Matches($html, '<script\b(?![^>]*\bsrc=)')
  if ($inlineScripts.Count -gt 0) { Add-Error "${prefix}найдены inline-<script> (заблокирует CSP)" } else { Add-Pass "${prefix}нет inline-скриптов" }

  if ($html -match '<style\b') { Add-Error "${prefix}найден <style> внутри HTML" } else { Add-Pass "${prefix}нет <style> в HTML" }

  $handlers = @{}
  foreach ($m in [regex]::Matches($html, '\son[a-z]+\s*=')) {
    $handlers[$m.Value] = $true
  }
  if ($handlers.Count -gt 0) { Add-Error "${prefix}inline-обработчики событий: $($handlers.Keys -join ', ')" } else { Add-Pass "${prefix}нет inline-обработчиков" }

  if ($html -match '\sstyle\s*=') { Add-Error "${prefix}найден inline style= (заблокирует CSP)" } else { Add-Pass "${prefix}нет inline-style" }

  # ID и уникальность
  $ids = New-Object 'System.Collections.Generic.List[string]'
  foreach ($m in [regex]::Matches($html, '\sid="([^"]+)"')) {
    $ids.Add($m.Groups[1].Value)
  }
  $duplicateIds = $ids | Group-Object | Where-Object { $_.Count -gt 1 }
  if ($duplicateIds) {
    foreach ($dup in $duplicateIds) { Add-Error "${prefix}дублируется id=`"$($dup.Name)`" ($($dup.Count) раза)" }
  } else {
    Add-Pass "${prefix}все id уникальны ($($ids.Count) шт.)"
  }

  # Якоря
  $anchorOk = $true
  foreach ($m in [regex]::Matches($html, 'href="#([^"]+)"')) {
    $target = $m.Groups[1].Value
    if (-not $ids.Contains($target)) {
      Add-Error "${prefix}якорь #$target никуда не ведёт"
      $anchorOk = $false
    }
  }
  if ($html -match 'href="#"') {
    Add-Error "${prefix}есть пустой href=`"#`""
    $anchorOk = $false
  }
  if ($anchorOk) { Add-Pass "${prefix}все якоря указывают на существующие id" }

  # Локальные ресурсы
  $refsOk = $true
  foreach ($m in [regex]::Matches($html, '(?:href|src)="([^"]+)"')) {
    $ref = $m.Groups[1].Value
    if ($ref -match '^(https?:|mailto:|tel:|data:|#)') { continue }
    $clean = $ref.Split('?')[0].Split('#')[0]
    if ($clean -eq '') { continue }
    $localPath = Join-Path $root ($clean -replace '/', [System.IO.Path]::DirectorySeparatorChar)
    if (-not (Test-Path -LiteralPath $localPath -PathType Leaf)) {
      Add-Error "${prefix}битая локальная ссылка: $ref"
      $refsOk = $false
    }
  }
  if ($refsOk) { Add-Pass "${prefix}все локальные ссылки существуют" }

  # aria-ссылки
  $ariaOk = $true
  foreach ($attr in @('aria-describedby', 'aria-labelledby', 'aria-controls')) {
    foreach ($m in [regex]::Matches($html, "$attr=`"([^`"]+)`"")) {
      foreach ($target in $m.Groups[1].Value.Split(' ')) {
        if ($target -and -not $ids.Contains($target)) {
          Add-Error "${prefix}$attr ссылается на несуществующий id `"$target`""
          $ariaOk = $false
        }
      }
    }
  }
  if ($ariaOk) { Add-Pass "${prefix}все aria-ссылки валидны" }

  # Изображения
  $imgOk = $true
  foreach ($m in [regex]::Matches($html, '<img\b[^>]*>')) {
    if ($m.Value -notmatch '\balt="') {
      Add-Error "${prefix}<img> без alt: $($m.Value.Substring(0, [Math]::Min(60, $m.Value.Length)))"
      $imgOk = $false
    }
  }
  if ($imgOk) { Add-Pass "${prefix}у всех img есть alt" }

  # Кнопки
  $buttonOk = $true
  foreach ($m in [regex]::Matches($html, '<button\b[^>]*>')) {
    if ($m.Value -notmatch '\stype=') {
      Add-Error "${prefix}<button> без атрибута type"
      $buttonOk = $false
    }
  }
  if ($buttonOk) { Add-Pass "${prefix}у всех button указан type" }

  # Поля и подписи
  $controlOk = $true
  foreach ($m in [regex]::Matches($html, '<(?:input|textarea|select)\b[^>]*\bid="([^"]+)"[^>]*>')) {
    $controlId = $m.Groups[1].Value
    $hasLabel = $html -match ('for="' + [regex]::Escape($controlId) + '"')
    $hasAria = $m.Value -match '\saria-label='
    if (-not $hasLabel -and -not $hasAria) {
      Add-Error "${prefix}у поля #$controlId нет <label for> и aria-label"
      $controlOk = $false
    }
  }
  if ($controlOk) { Add-Pass "${prefix}все поля связаны с подписями" }

  if ($html -match '\bid="callback-form"') {
    foreach ($requiredId in @('f-name', 'f-phone', 'f-consent')) {
      if ($html -match ('<input\b[^>]*\bid="' + [regex]::Escape($requiredId) + '"[^>]*\brequired')) {
        Add-Pass "${prefix}поле #$requiredId обязательное"
      } else {
        Add-Error "${prefix}у поля #$requiredId нет required"
      }
    }
  }

  # Секции
  $sectionOk = $true
  foreach ($m in [regex]::Matches($html, '<section\b[^>]*>')) {
    if ($m.Value -notmatch '\saria-(labelledby|label)=') {
      Add-Error "${prefix}секция без aria-labelledby/aria-label"
      $sectionOk = $false
    }
  }
  if ($sectionOk) { Add-Pass "${prefix}все секции подписаны для скринридеров" }

  # Ссылки и кнопки непустые
  $emptyLinks = 0
  foreach ($m in [regex]::Matches($html, '(?s)<a\b([^>]*)>(.*?)</a>')) {
    $attrs = $m.Groups[1].Value
    $text = [regex]::Replace($m.Groups[2].Value, '<[^>]+>', '').Trim()
    if ($text -eq '' -and $attrs -notmatch '\saria-label=') {
      Add-Error "${prefix}ссылка без текста и aria-label"
      $emptyLinks++
    }
  }
  if ($emptyLinks -eq 0) { Add-Pass "${prefix}все ссылки имеют доступное имя" }

  # Один h1
  $h1Count = [regex]::Matches($html, '<h1\b').Count
  if ($h1Count -eq 1) { Add-Pass "${prefix}ровно один h1" } else { Add-Error "${prefix}h1 на странице: $h1Count (нужен один)" }

  # Баланс контейнерных тегов
  $tagOk = $true
  foreach ($tag in $containerTags) {
    $open = [regex]::Matches($html, "(?i)<$tag(?=[\s>])").Count
    $close = [regex]::Matches($html, "(?i)</$tag>").Count
    if ($open -ne $close) {
      Add-Error "${prefix}тег <$tag>: открыто $open, закрыто $close"
      $tagOk = $false
    }
  }
  if ($tagOk) { Add-Pass "${prefix}контейнерные теги сбалансированы" }

  # Внешние ссылки в новом окне
  $blankOk = $true
  foreach ($m in [regex]::Matches($html, '<a\b[^>]*target="_blank"[^>]*>')) {
    if ($m.Value -notmatch 'rel="[^"]*noopener') {
      Add-Error "${prefix}target=`"_blank`" без rel=noopener"
      $blankOk = $false
    }
  }
  if ($blankOk) { Add-Pass "${prefix}внешние ссылки безопасны" }
}

# Страницы находятся автоматически: новая вёрстка попадает под аудит сразу,
# без правки списка файлов в этом скрипте.
$htmlFiles = @(Get-ChildItem -LiteralPath $root -Filter '*.html' -File | Sort-Object Name | ForEach-Object { $_.Name })

if ($htmlFiles.Count -eq 0) {
  Add-Error 'В корне проекта не найдено ни одного HTML-файла'
} else {
  Add-Pass "Страниц для проверки: $($htmlFiles.Count) — $($htmlFiles -join ', ')"
}

foreach ($htmlFile in $htmlFiles) {
  $full = Join-Path $root $htmlFile
  if (Test-Path -LiteralPath $full) {
    Test-HtmlFile $full
  }
}

# ---------------------------------------------------------------------------
# 3. CSS
# ---------------------------------------------------------------------------

$cssPath = Join-Path $root 'assets/css/style.css'
if (Test-Path -LiteralPath $cssPath) {
  $css = Read-Utf8 $cssPath
  $cssClean = [regex]::Replace($css, '(?s)/\*.*?\*/', '')

  $openBraces = ([regex]::Matches($cssClean, '\{')).Count
  $closeBraces = ([regex]::Matches($cssClean, '\}')).Count
  if ($openBraces -eq $closeBraces) { Add-Pass "CSS: фигурные скобки сбалансированы ($openBraces блоков)" } else { Add-Error "CSS: дисбаланс скобок — $openBraces открыто, $closeBraces закрыто" }

  $openParens = ([regex]::Matches($cssClean, '\(')).Count
  $closeParens = ([regex]::Matches($cssClean, '\)')).Count
  if ($openParens -eq $closeParens) { Add-Pass "CSS: круглые скобки сбалансированы" } else { Add-Error "CSS: дисбаланс круглых скобок" }

  foreach ($token in @('--ink', '--paper', '--accent')) {
    if ($css -match ([regex]::Escape($token) + '\s*:')) { Add-Pass "CSS: токен $token задан" } else { Add-Error "CSS: нет токена $token" }
  }

  if ($css -match '@media\s*\(prefers-reduced-motion:\s*reduce\)') { Add-Pass 'CSS: учтён prefers-reduced-motion' } else { Add-Error 'CSS: нет правил для prefers-reduced-motion' }

  if ($css -match ':focus-visible') { Add-Pass 'CSS: есть :focus-visible' } else { Add-Error 'CSS: нет :focus-visible' }

  if ($css -match '@media\s*\(max-width:\s*1024px\)') { Add-Pass 'CSS: есть мобильный брейкпоинт 1024px' } else { Add-Warn 'CSS: не найден брейкпоинт 1024px' }

  $importantCount = ([regex]::Matches($css, '(?i)!important')).Count
  if ($importantCount -eq 0) { Add-Pass 'CSS: !important не используется' } else { Add-Warn "CSS: !important встречается $importantCount раз" }

  if ($css -match 'url\(["'']?http://') { Add-Warn 'CSS: есть внешний ресурс по http://' } else { Add-Pass 'CSS: внешних http:// ресурсов нет' }
}

# ---------------------------------------------------------------------------
# 4. JS
# ---------------------------------------------------------------------------

$jsPath = Join-Path $root 'assets/js/main.js'
if (Test-Path -LiteralPath $jsPath) {
  $js = Read-Utf8 $jsPath

  if ($js -match "'use strict'") { Add-Pass 'JS: строгий режим включён' } else { Add-Error 'JS: нет "use strict"' }

  $jsForbidden = @{
    '\beval\s*\(' = 'eval()'
    'new\s+Function' = 'new Function'
    'document\.write' = 'document.write'
    '\.innerHTML' = 'innerHTML'
    'localStorage' = 'localStorage (ПДн нельзя хранить в браузере)'
    'sessionStorage' = 'sessionStorage'
  }
  foreach ($key in $jsForbidden.Keys) {
    if ($js -match $key) { Add-Error "JS: запрещённый приём — $($jsForbidden[$key])" } else { Add-Pass "JS: нет $($jsForbidden[$key])" }
  }

  $jsOpenBraces = ([regex]::Matches($js, '\{')).Count
  $jsCloseBraces = ([regex]::Matches($js, '\}')).Count
  if ($jsOpenBraces -eq $jsCloseBraces) { Add-Pass 'JS: фигурные скобки сбалансированы' } else { Add-Error 'JS: дисбаланс фигурных скобок' }

  $jsOpenParens = ([regex]::Matches($js, '\(')).Count
  $jsCloseParens = ([regex]::Matches($js, '\)')).Count
  if ($jsOpenParens -eq $jsCloseParens) { Add-Pass 'JS: круглые скобки сбалансированы' } else { Add-Error 'JS: дисбаланс круглых скобок' }

  if ($js -match 'addEventListener') { Add-Pass 'JS: события навешаны через addEventListener' } else { Add-Warn 'JS: нет addEventListener' }
  if ($js -match 'preventDefault') { Add-Pass 'JS: отправка формы перехвачена' } else { Add-Error 'JS: форма не перехватывается preventDefault' }
  if ($js -match 'textContent') { Add-Pass 'JS: текст выводится через textContent' } else { Add-Warn 'JS: не найден textContent' }
}

# ---------------------------------------------------------------------------
# 5. Контраст (WCAG 2.1)
# ---------------------------------------------------------------------------

$contrastPairs = @(
  @{ Name = 'Основной текст на фоне'; Fg = 'F2EEE3'; Bg = '0B0C0A'; Min = 4.5 },
  @{ Name = 'Приглушённый текст на фоне'; Fg = '8D948C'; Bg = '0B0C0A'; Min = 4.5 },
  @{ Name = 'Приглушённый текст на панели'; Fg = '8D948C'; Bg = '121410'; Min = 4.5 },
  @{ Name = 'Акцент на фоне'; Fg = 'FF4B1F'; Bg = '0B0C0A'; Min = 4.5 },
  @{ Name = 'Текст на акцентной кнопке'; Fg = '0B0C0A'; Bg = 'FF4B1F'; Min = 4.5 },
  @{ Name = 'Тёмный акцент на бумаге'; Fg = 'B7350C'; Bg = 'F2EEE3'; Min = 4.5 },
  @{ Name = 'Приглушённый текст на бумаге'; Fg = '57594F'; Bg = 'F2EEE3'; Min = 4.5 },
  @{ Name = 'Чернила на бумаге'; Fg = '0B0C0A'; Bg = 'F2EEE3'; Min = 7.0 }
)

foreach ($pair in $contrastPairs) {
  $ratio = Get-Contrast $pair.Fg $pair.Bg
  $rounded = [Math]::Round($ratio, 2)
  if ($ratio -ge $pair.Min) {
    Add-Pass ("Контраст: {0} — {1}:1 (норма {2}:1)" -f $pair.Name, $rounded, $pair.Min)
  } else {
    Add-Error ("Контраст: {0} — {1}:1, нужно минимум {2}:1" -f $pair.Name, $rounded, $pair.Min)
  }
}

# ---------------------------------------------------------------------------
# 6. Отчёт
# ---------------------------------------------------------------------------

Write-Host ''
Write-Host '  ШЕСТЕРЁНКА · САМОПРОВЕРКА КОДА' -ForegroundColor White
Write-Host '  ================================' -ForegroundColor White
Write-Host ''

if ($script:warnings.Count -gt 0) {
  foreach ($warning in $script:warnings) {
    Write-Host "  [~] $warning" -ForegroundColor Yellow
  }
  Write-Host ''
}

if ($script:errors.Count -gt 0) {
  foreach ($errorItem in $script:errors) {
    Write-Host "  [x] $errorItem" -ForegroundColor Red
  }
  Write-Host ''
  Write-Host ("  Итог: {0} проверок пройдено, {1} ошибок, {2} предупреждений." -f $script:passCount, $script:errors.Count, $script:warnings.Count) -ForegroundColor Red
  exit 1
} else {
  Write-Host ("  Итог: {0} проверок пройдено, ошибок нет, предупреждений: {1}." -f $script:passCount, $script:warnings.Count) -ForegroundColor Green
  exit 0
}