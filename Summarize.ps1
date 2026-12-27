param([Parameter(Mandatory,Position=0,ValueFromRemainingArguments)][string[]]$Report)
$ErrorActionPreference="Stop"
function Measure-FieldQuantile($Rows,$Column,$Fraction) {
    $values=@($Rows | ForEach-Object { if($_.$Column -match '^[0-9]+(\.[0-9]+)?$'){ [double]$_.$Column } } | Sort-Object)
    if(!$values.Count){return 'NA'}
    return $values[[Math]::Ceiling($Fraction*$values.Count)-1]
}
foreach ($path in $Report) {
    $rows=@(Import-Csv -LiteralPath $path)
    if(!$rows.Count -or !$rows[0].PSObject.Properties['path']){throw "Expected Nightshift CSV in $path"}
    foreach($group in ($rows | Group-Object path)){
        $r=$group.Group
        $last=$r[-1]
        $timeout=if($last.PSObject.Properties['probe_timeout_pct']){'probe_timeout_pct'}else{'probe_loss_pct'}
        [pscustomobject]@{
            File=Split-Path -Leaf $path
            Role=$last.role
            Path=$group.Name
            Reports=$r.Count
            MedianSmoothedMs=Measure-FieldQuantile $r 'rtt_ms' .5
            P95SmoothedMs=Measure-FieldQuantile $r 'rtt_ms' .95
            PeakProbeTimeoutPct=Measure-FieldQuantile $r $timeout 1
            PeakUpdateGapMs=Measure-FieldQuantile $r 'max_update_gap_ms' 1
            PeakFrameMs=Measure-FieldQuantile $r 'max_frame_ms' 1
            MaxWebSocketQueueBytes=Measure-FieldQuantile $r 'ws_queue_B' 1
            PeakENetLossPct=Measure-FieldQuantile $r 'enet_loss_pct' 1
            MissingUDP=$last.udp_missing_after64
            FinalizedUDP=$last.udp_observed_window_total
            DuplicateUDP=$last.duplicates
            ReorderedUDP=$last.late
            LastNAT=$last.nat
        }
    }
}
