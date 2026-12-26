[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$CaptureDir)

$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing

function Read-ChatFrame([string]$Path) {
    $frame=[System.Drawing.Bitmap]::new($Path)
    try {
        if ($frame.Width -ne 1920 -or $frame.Height -ne 1080) {
            throw "$Path is $($frame.Width)x$($frame.Height), expected a 1920x1080 capture."
        }
        # This patch is open sky in both cameras. Avoid the horizon, the sun and the HUD.
        $samples=0; $white=0; $luma=0.0; $gradient=0.0; $rows=0
        for ($y=48; $y -le 168; $y+=12) {
            $left=$frame.GetPixel(800,$y); $right=$frame.GetPixel(1720,$y)
            $gradient+=.2126*([int]$right.R-$left.R)+.7152*([int]$right.G-$left.G)+.0722*([int]$right.B-$left.B)
            $rows++
            for ($x=800; $x -le 1400; $x+=24) {
                $p=$frame.GetPixel($x,$y)
                $samples++
                $luma+=.2126*$p.R+.7152*$p.G+.0722*$p.B
                if ($p.R -ge 250 -and $p.G -ge 250 -and $p.B -ge 250) { $white++ }
            }
        }
        # The conversation panel has a continuous gold rule across its top.
        $bar=-1
        for ($y=620; $y -le 820; $y++) {
            $gold=$true
            foreach ($x in 420,650,900,1100,1420) {
                $p=$frame.GetPixel($x,$y)
                if ($p.R -lt 215 -or $p.G -lt 145 -or $p.B -gt 68) { $gold=$false; break }
            }
            if ($gold) { $bar=$y; break }
        }
        if ($bar -lt 0) { throw "No conversation panel edge in $Path" }
        return [pscustomobject]@{Bar=$bar; Luma=$luma/$samples; White=$white/$samples; Gradient=$gradient/$rows}
    } finally { $frame.Dispose() }
}

$ref=Read-ChatFrame (Join-Path $CaptureDir 'godot-resident-chat.png')
$ue=Read-ChatFrame (Join-Path $CaptureDir 'resident-chat.png')
foreach ($entry in @(@('Godot',$ref),@('UE',$ue))) {
    $v=$entry[1]
    '{0}: panel y={1}px, mean sky luma={2:F1}/255, clipped sky={3:P1}, left-to-right difference={4:F1}' -f $entry[0],$v.Bar,$v.Luma,$v.White,$v.Gradient
}
if ([Math]::Abs($ref.Bar-$ue.Bar) -gt 3) { throw 'Conversation panel placement differs by more than 3 pixels.' }
if ($ue.White -gt $ref.White+.10 -or [Math]::Abs($ref.Luma-$ue.Luma) -gt 40) {
    throw 'The dusk sky is clipped or differs by more than 40 display levels from the reference.'
}
if ($ref.Gradient*$ue.Gradient -le 0) { throw 'The sunset is on the opposite side of the sky from the reference.' }
