# Build the portable sign texture from the same 32 words and Korean font used in the city.
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$projectDir=Split-Path -Parent $PSScriptRoot
$source=Get-Content -LiteralPath (Join-Path $projectDir 'Content/CityData/shops.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$words=@{}
foreach ($row in $source.signs) { $words[$row[0]]=$row[8] }
$fonts=[Drawing.Text.PrivateFontCollection]::new()
$fonts.AddFontFile((Resolve-Path (Join-Path $projectDir '../native/art/Korean.ttf')).Path)
$font=[Drawing.Font]::new($fonts.Families[0],96,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
$bmp=[Drawing.Bitmap]::new(2048,2048)
$g=[Drawing.Graphics]::FromImage($bmp)
$g.Clear([Drawing.Color]::Black)
$g.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAliasGridFit
$format=[Drawing.StringFormat]::GenericTypographic.Clone()
$format.FormatFlags=$format.FormatFlags -bor [Drawing.StringFormatFlags]::MeasureTrailingSpaces
foreach ($id in $words.Keys) {
    $index=[int]$id.Substring(8)
    $word=$words[$id]
    $size=$g.MeasureString($word,$font,[int]::MaxValue,$format)
    $g.ResetTransform()
    $g.TranslateTransform(4+512*($index%4),4+256*[math]::Floor($index/4))
    $g.ScaleTransform(504/$size.Width,248/$size.Height)
    $g.DrawString($word,$font,[Drawing.Brushes]::White,0,0,$format)
    $g.ResetTransform()
}
$bmp.Save((Join-Path $projectDir 'SourceArt/ShopSigns.png'),[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()
$font.Dispose()
$fonts.Dispose()
