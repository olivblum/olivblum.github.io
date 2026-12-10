@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: === KONFIGURATION ===
set "SITE_DIR=G:\Meine Ablage\Webseite\OlivBlum"
set "IMG_DIR=%SITE_DIR%\assets\images"
set "YML_FILE=%SITE_DIR%\_data\photos.yml"
set "PREFIX=Foto_sw"
:: =====================

:: Prüfen ob exiftool verfügbar ist
where exiftool >nul 2>nul
if errorlevel 1 (
    echo [FEHLER] exiftool wurde im PATH nicht gefunden.
    echo Bitte CMD neu starten oder Installation pruefen.
    pause
    exit /b 1
)

:: Bildpfad per Drag & Drop oder Eingabe holen
set "INPUT_IMG=%~1"
if "%INPUT_IMG%"=="" (
    set /p "INPUT_IMG=Pfad zum Bild eingeben (oder Datei einfach auf die .bat ziehen): "
)
set "INPUT_IMG=%INPUT_IMG:"=%"

if not exist "%INPUT_IMG%" (
    echo [FEHLER] Datei nicht gefunden: "%INPUT_IMG%"
    pause
    exit /b 1
)

:: Zielordner sicherstellen
if not exist "%IMG_DIR%" mkdir "%IMG_DIR%"

:: Nächste freie Nummer für Foto_swX ermitteln
set /a "NEXT_NUM=1"
:find_free
if exist "%IMG_DIR%\%PREFIX%!NEXT_NUM!.jpg" (
    set /a "NEXT_NUM+=1"
    goto find_free
)
set "DEFAULT_NAME=%PREFIX%!NEXT_NUM!"

echo.
set "CUSTOM_NAME="
set /p "CUSTOM_NAME=Dateiname ohne .jpg [ENTER fuer %DEFAULT_NAME%]: "
if "%CUSTOM_NAME%"=="" (
    set "CLEAN_NAME=%DEFAULT_NAME%"
) else (
    for /f "usebackq delims=" %%S in (`powershell -NoProfile -Command "$n = '%CUSTOM_NAME%'; $n = $n -replace 'ä','ae' -replace 'ö','oe' -replace 'ü','ue' -replace 'ß','ss' -replace 'Ä','Ae' -replace 'Ö','Oe' -replace 'Ü','Ue'; $n = $n -replace '[^a-zA-Z0-9_\-]', '_'; $n = $n -replace '_+', '_'; $n.Trim('_')"`) do set "CLEAN_NAME=%%S"
)

set "TARGET_FILE=%IMG_DIR%\%CLEAN_NAME%.jpg"
if exist "%TARGET_FILE%" (
    set "TS=%TIME:~0,2%%TIME:~3,2%%TIME:~6,2%"
    set "TS=!TS: =0!"
    set "CLEAN_NAME=%CLEAN_NAME%_!TS!"
    set "TARGET_FILE=%IMG_DIR%\!CLEAN_NAME!.jpg"
)

echo.
echo [1/3] Lese EXIF-Daten akkurat mit ExifTool aus...
set "CAM="
set "EXP="
set "LENS="
set "APER="

for /f "usebackq delims=" %%A in (`exiftool -s3 -Model "%INPUT_IMG%" 2^>nul`) do set "CAM=%%A"
for /f "usebackq delims=" %%A in (`exiftool -s3 -ExposureTime "%INPUT_IMG%" 2^>nul`) do set "EXP=%%A"
for /f "usebackq delims=" %%A in (`exiftool -s3 -FNumber "%INPUT_IMG%" 2^>nul`) do set "APER=%%A"

:: Objektiv mehrstufig prüfen (Standard EXIF -> MakerNotes LensID -> LensType)
for /f "usebackq delims=" %%A in (`exiftool -s3 -LensModel "%INPUT_IMG%" 2^>nul`) do set "LENS=%%A"
if "%LENS%"=="" (
    for /f "usebackq delims=" %%A in (`exiftool -s3 -LensID "%INPUT_IMG%" 2^>nul`) do set "LENS=%%A"
)
if "%LENS%"=="" (
    for /f "usebackq delims=" %%A in (`exiftool -s3 -LensType "%INPUT_IMG%" 2^>nul`) do set "LENS=%%A"
)
:: Falls ExifTool bei manuellen Objektiven "Unknown" oder "----" liefert, leeren
echo %LENS% | findstr /i "Unknown ----" >nul && set "LENS="

if not "%EXP%"=="" set "EXP=%EXP% s"
if not "%APER%"=="" set "APER=f/%APER%"

echo       Kamera:   %CAM%
echo       Zeit:     %EXP%
echo       Objektiv: %LENS%
echo       Blende:   %APER%

:: Falls kein elektronisches Objektiv erkannt wurde (z.B. M39-Adapter), manuelle Option anbieten
if "%LENS%"=="" (
    echo.
    set /p "LENS=Kein Objektiv in EXIF erkannt. Manuell eintragen [ENTER fuer leer]: "
)

echo.
echo [2/3] Optimiere Bild (max. 2000px, JPG 85%%) und uebernehme nur Basis-EXIF...
powershell -NoProfile -Command "Add-Type -AssemblyName System.Drawing; $img = [System.Drawing.Image]::FromFile('%INPUT_IMG%'); if ($img.PropertyIdList -contains 274) { $o = [BitConverter]::ToUInt16($img.GetPropertyItem(274).Value, 0); switch ($o) { 2 { $img.RotateFlip('RotateNoneFlipX') } 3 { $img.RotateFlip('Rotate180FlipNone') } 4 { $img.RotateFlip('Rotate180FlipX') } 5 { $img.RotateFlip('Rotate90FlipX') } 6 { $img.RotateFlip('Rotate90FlipNone') } 7 { $img.RotateFlip('Rotate270FlipX') } 8 { $img.RotateFlip('Rotate270FlipNone') } } }; $max = 2000; $w = $img.Width; $h = $img.Height; if ($w -gt $max -or $h -gt $max) { if ($w -ge $h) { $nw = $max; $nh = [int][Math]::Round($h * ($max / $w)) } else { $nh = $max; $nw = [int][Math]::Round($w * ($max / $h)) } } else { $nw = $w; $nh = $h }; $bmp = New-Object System.Drawing.Bitmap($nw, $nh); $g = [System.Drawing.Graphics]::FromImage($bmp); $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic; $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality; $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality; $g.DrawImage($img, 0, 0, $nw, $nh); $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }; $ep = New-Object System.Drawing.Imaging.EncoderParameters(1); $ep.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, 85L); $bmp.Save('%TARGET_FILE%', $codec, $ep); $g.Dispose(); $bmp.Dispose(); $img.Dispose();"

if not exist "%TARGET_FILE%" (
    echo [FEHLER] Bild konnte nicht gespeichert werden.
    pause
    exit /b 1
)

:: Nur gewünschte Tags sauber per ExifTool in die neue Web-Datei schreiben (alles andere bleibt gestrippt)
exiftool -overwrite_original -TagsFromFile "%INPUT_IMG%" -Make -Model -ExposureTime -FNumber -ISO -FocalLength -LensModel="%LENS%" "%TARGET_FILE%" >nul 2>nul

echo       Gespeichert: %TARGET_FILE%

echo.
echo [3/3] Metadaten fuer photos.yml eingeben (ENTER fuer leer):
set /p "ALT_TXT=Alt-Text (Bildbeschreibung): "
set /p "CAP_TXT=Caption (Ort oder Titel):    "
set /p "LOC_TXT=Location (z.B. Japan):       "

:: Sauber als UTF-8 (ohne BOM) an photos.yml anhängen
powershell -NoProfile -Command "$ymlPath = '%YML_FILE%'; $q = [char]34; $alt = if ($env:ALT_TXT) { $env:ALT_TXT.Replace($q, '''') } else { '' }; $cap = if ($env:CAP_TXT) { $env:CAP_TXT.Replace($q, '''') } else { '' }; $loc = $env:LOC_TXT; $cam = if ($env:CAM) { $env:CAM.Replace($q, '''') } else { '' }; $exp = if ($env:EXP) { $env:EXP.Replace($q, '''') } else { '' }; $lens = if ($env:LENS) { $env:LENS.Replace($q, '''') } else { '' }; $aper = if ($env:APER) { $env:APER.Replace($q, '''') } else { '' }; $locLine = if ([string]::IsNullOrWhiteSpace($loc)) { '  location: ' + $q + $q } else { '  location: ' + $loc }; $lines = @('', ('- image: ' + $q + '/assets/images/%CLEAN_NAME%.jpg' + $q), ('  alt: ' + $q + $alt + $q), ('  caption: ' + $q + $cap + $q), $locLine, ('  camera: ' + $q + $cam + $q), ('  exposure: ' + $q + $exp + $q), ('  lens: ' + $q + $lens + $q), ('  aperture: ' + $q + $aper + $q)); $block = ($lines -join [Environment]::NewLine) + [Environment]::NewLine; $utf8NoBom = New-Object System.Text.UTF8Encoding $false; [System.IO.File]::AppendAllText($ymlPath, $block, $utf8NoBom);"

echo.
echo [FERTIG] Eintrag erfolgreich an %YML_FILE% angehaengt!
pause