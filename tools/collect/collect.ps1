# קורא SMS שהתקבלו מגיבוי אייפון לא מוצפן, מוחק פרטים מזהים ושומר קובץ לשולחן העבודה.
# לא שולח שום דבר ברשת.
param([string[]]$BackupRoot, [string]$OutFile, [switch]$NoUi, [switch]$DeleteBackup)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms

function Show-Note($text) {
    if ($NoUi) { Write-Output $text; return }
    $rtl = [System.Windows.Forms.MessageBoxOptions]'RtlReading, RightAlign'
    [void][System.Windows.Forms.MessageBox]::Show($text, 'SMS', 'OK', 'Information', 'Button1', $rtl)
}

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class Db {
    const string Dll = "winsqlite3.dll";
    [DllImport(Dll)] static extern int sqlite3_open_v2(byte[] file, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(Dll)] static extern int sqlite3_prepare_v2(IntPtr db, byte[] sql, int n, out IntPtr st, IntPtr tail);
    [DllImport(Dll)] static extern int sqlite3_step(IntPtr st);
    [DllImport(Dll)] static extern IntPtr sqlite3_column_blob(IntPtr st, int i);
    [DllImport(Dll)] static extern int sqlite3_column_bytes(IntPtr st, int i);
    [DllImport(Dll)] static extern int sqlite3_finalize(IntPtr st);
    [DllImport(Dll)] static extern int sqlite3_close(IntPtr db);
    static byte[] Z(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
    public static List<byte[][]> Query(string file, string sql, int columns) {
        IntPtr db, st;
        if (sqlite3_open_v2(Z(file), out db, 2, IntPtr.Zero) != 0) throw new Exception("open failed");
        try {
            if (sqlite3_prepare_v2(db, Z(sql), -1, out st, IntPtr.Zero) != 0) throw new Exception("query failed");
            var rows = new List<byte[][]>();
            int rc;
            while ((rc = sqlite3_step(st)) == 100) {
                var row = new byte[columns][];
                for (int i = 0; i < columns; i++) {
                    IntPtr p = sqlite3_column_blob(st, i);
                    int n = sqlite3_column_bytes(st, i);
                    row[i] = new byte[n];
                    if (n > 0) Marshal.Copy(p, row[i], 0, n);
                }
                rows.Add(row);
            }
            sqlite3_finalize(st);
            if (rc != 101) throw new Exception("read failed");
            return rows;
        } finally { sqlite3_close(db); }
    }
}
'@

# ב-iOS חדש הטקסט שמור לעיתים רק ב-attributedBody
function Get-BodyText([byte[]]$blob) {
    $latin = [Text.Encoding]::GetEncoding(28591).GetString($blob)
    $i = $latin.IndexOf('NSString')
    if ($i -lt 0) { return '' }
    $i = $latin.IndexOf('+', $i)
    if ($i -lt 0 -or $i + 1 -ge $blob.Length) { return '' }
    $i++
    $n = [int]$blob[$i]; $i++
    if ($n -eq 0x81) { $n = [BitConverter]::ToUInt16($blob, $i); $i += 2 }
    elseif ($n -eq 0x82) { $n = [BitConverter]::ToInt32($blob, $i); $i += 4 }
    if ($n -le 0 -or $i + $n -gt $blob.Length) { return '' }
    [Text.Encoding]::UTF8.GetString($blob, $i, $n)
}

# אותם כללים כמו ב-data/anonymize.py
function Protect-Text([string]$text) {
    $text = $text -replace '[\w.+-]+@[\w-]+(?:\.[\w-]+)+', '<EMAIL>'
    $url = '(?i)<URL:[^>]*>|(?:https?://|www\.)[^\s<>"'']+|(?<![a-z0-9])(?:[a-z0-9][a-z0-9-]*\.)+(?:com|net|org|info|co\.il|org\.il|gov\.il|ly|me|io|xyz|top|link)\b(?:/[^\s<>"'']*)?'
    $text = [regex]::Replace($text, $url, [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        if ($m.Value.StartsWith('<')) { return $m.Value }
        $site = (($m.Value -replace '(?i)^https?://', '') -split '[/?#]')[0].TrimEnd('.,!:;)'.ToCharArray()).ToLower()
        "<URL:$(($site -split '@')[-1])>"
    })
    $text = $text -replace '(?<!\d)(?:\+?972[-\s]?|0)(?:[23489]|[57]\d)(?:[-\s]?\d){7}(?!\d)', '<PHONE>'
    $text = $text -replace '((?:קוד|אסמכת[אה]|אישור|סידורי|הזמנה|משלוח)[^\d\n<.!?]{0,20}?)(?<![A-Za-z0-9])(?=[A-Za-z-]*\d)[A-Za-z0-9-]{3,}(?![A-Za-z0-9]|[,.]\d|\s*(?:₪|ש"ח|ש״ח))', '$1XX'
    [regex]::Replace($text, '(<[^>]*>)|\d+(?:[-,.:/]\d+)*', [System.Text.RegularExpressions.MatchEvaluator] {
        param($m)
        if ($m.Groups[1].Success) { $m.Value } else { 'XX' }
    })
}

try {
    if (-not $BackupRoot) {
        $BackupRoot = "$env:USERPROFILE\Apple\MobileSync\Backup", "$env:APPDATA\Apple Computer\MobileSync\Backup"
    }
    $backup = $BackupRoot | Where-Object { Test-Path $_ } |
        ForEach-Object { Get-ChildItem $_ -Directory } |
        ForEach-Object { Join-Path $_.FullName '3d\3d0d7e5fb2ce288813306e4d4636395e047a3d28' } |
        Where-Object { Test-Path $_ } | ForEach-Object { Get-Item $_ } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $backup) { throw 'לא נמצא גיבוי של אייפון. קודם יוצרים גיבוי לפי ההוראות.' }

    $stream = $backup.OpenRead()
    $head = New-Object byte[] 15
    [void]$stream.Read($head, 0, 15)
    $stream.Close()
    if ([Text.Encoding]::ASCII.GetString($head) -ne 'SQLite format 3') {
        throw 'הגיבוי מוצפן. מבטלים את סימון ההצפנה ויוצרים גיבוי חדש.'
    }

    $copy = Join-Path ([IO.Path]::GetTempPath()) "sms-$([guid]::NewGuid()).db"
    Copy-Item $backup.FullName $copy
    try {
        $rows = [Db]::Query($copy, "SELECT text, attributedBody FROM message WHERE is_from_me = 0 AND service IN ('SMS','RCS') ORDER BY date DESC", 2)
    } finally { Remove-Item $copy -Force }

    $source = 'friend-' + [guid]::NewGuid().ToString().Substring(0, 4)
    $sha = [Security.Cryptography.SHA256]::Create()
    $seen = @{}
    $out = foreach ($row in $rows) {
        $text = [Text.Encoding]::UTF8.GetString($row[0])
        if (-not $text -and $row[1].Length) { $text = Get-BodyText $row[1] }
        $text = (Protect-Text ($text -replace '\s+', ' ')).Replace([string][char]0xFFFC, '').Trim()
        if (-not $text -or $seen.ContainsKey($text)) { continue }
        $seen[$text] = $true
        $hash = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text))
        $id = [BitConverter]::ToString($hash, 0, 6).Replace('-', '').ToLower()
        [pscustomobject]@{ id = $id; text = $text; label = ''; source = $source; group_id = '' }
    }
    if (-not $out) { throw 'לא נמצאו הודעות SMS בגיבוי.' }

    if (-not $OutFile) { $OutFile = Join-Path ([Environment]::GetFolderPath('Desktop')) 'sms-messages.txt' }
    $csv = $out | ConvertTo-Csv -NoTypeInformation
    [IO.File]::WriteAllLines($OutFile, [string[]]$csv, (New-Object Text.UTF8Encoding $true))
    Show-Note "נשמרו $(@($out).Count) הודעות בקובץ sms-messages.txt בשולחן העבודה.`n`nלפני ששולחים: עוברים על הקובץ ומוחקים שמות, כתובות וכל הודעה שלא רוצים לשתף."
    if (-not $NoUi) {
        Start-Process notepad.exe "`"$OutFile`""
        $question = "בדקו את הקובץ שנפתח. אם הוא תקין, למחוק את הגיבוי מ-$($backup.LastWriteTime.ToString('dd/MM/yyyy HH:mm'))?`n`nהמחיקה היא של כל גיבוי האייפון, ואי אפשר לשחזר אותו.`nאם הקובץ לא תקין, או שזה הגיבוי היחיד שלכם ואתם רוצים לשמור אותו, לחצו לא."
        $rtl = [System.Windows.Forms.MessageBoxOptions]'RtlReading, RightAlign'
        $DeleteBackup = [System.Windows.Forms.MessageBox]::Show($question, 'SMS', 'YesNo', 'Warning', 'Button2', $rtl) -eq 'Yes'
    }
    if ($DeleteBackup) {
        Remove-Item -LiteralPath $backup.Directory.Parent.FullName -Recurse -Force
        Show-Note 'הגיבוי נמחק.'
    }
} catch {
    Show-Note $_.Exception.Message
    exit 1
}
