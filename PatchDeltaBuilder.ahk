; ==============================================================================
; DeltaPatchMaker.ahk — 增量补丁制作工具（单对模式，不读取任何配置文件）
;
; 输入：基线文件（旧 pak）+ 目标文件（新 pak），浏览选择或直接拖放
; 输出：delta_out\{md5}.dlt + 可直接粘贴进 manifest 的 delta_patch_info 配置段
; 校验：生成后调用与客户端完全相同的 DeltaApply.ahk 回放，产物 MD5 对答案
;
; 放置位置：与主程序 AION2_Chs_P.ahk 同目录（#Include 相对路径复用 lib）
;
; 文件格式（无压缩、无外部依赖，字节级操作全部走系统 API）：
;   偏移    长度  内容
;   0x00    8     Magic "AHKDLT01"
;   0x08    8     u64 old_size   基线文件大小
;   0x10    8     u64 new_size   产物文件大小
;   0x18    8     u64 instr_len  指令区总长度（含 LITERAL 内联数据）
;   0x20    ...   指令流，逐条顺序排列：
;                 { u32 type, u64 length, u64 param } 固定 20 字节指令头
;                 type=1 COPY    : 从基线文件 param 偏移拷贝 length 字节
;                 type=2 LITERAL : param 无效，指令头后紧跟 length 字节原始数据
;
; 依赖：ntdll\RtlMoveMemory（系统自带），无任何第三方 exe/dll。
; ==============================================================================

#Requires AutoHotkey v2.0
#SingleInstance Force
#Include ".\AutoHotkey\lib\DeltaApply.ahk"

; ===== 配置区 =====
global CFG := {
    OutDir: A_ScriptDir . "\delta_out",
    BlockSize: 8192,      ; 块匹配粒度
    MaxFileSize: 536870912, ; 512MB 上限（Buffer 全量加载保护）
    WarnRatio: 0.50,      ; delta/全量 ≥ 50% → 结果区标 WARN
    BadRatio: 0.80       ; ≥ 80% → 提示不建议发布增量
}
global g_Md5 := 0
global g_EdBase := 0
global g_EdNew := 0
global g_EdPrefix := 0
global g_EdResult := 0
global g_EdCfg := 0
global g_EdLog := 0
global g_SB := 0
global g_Btn := 0
global g_Running := false

; ==============================================================================
; MD5 会话：CryptAcquireContext 复用，块哈希循环免去反复 acquire
; ==============================================================================
class Md5Session {
    __New() {
        p := 0
        if (!DllCall("advapi32\CryptAcquireContextW", "Ptr*", &p, "Ptr", 0, "Ptr", 0, "UInt", 24, "UInt", 0xF0000000))
            throw Error("CryptAcquireContext 失败")
        this.hProv := p
    }
    Hash(Buf, Off, Len, ToHex := false) {
        h := 0
        if (!DllCall("advapi32\CryptCreateHash", "Ptr", this.hProv, "UInt", 0x8003, "UInt", 0, "UInt", 0, "Ptr*", &h))
            throw Error("CryptCreateHash 失败")
        DllCall("advapi32\CryptHashData", "Ptr", h, "Ptr", Buf.Ptr + Off, "UInt", Len, "UInt", 0)
        n := 16
        hb := Buffer(16)
        DllCall("advapi32\CryptGetHashParam", "Ptr", h, "UInt", 0x0002, "Ptr", hb.Ptr, "UInt*", &n, "UInt", 0)
        DllCall("advapi32\CryptDestroyHash", "Ptr", h)
        if (ToHex) {
            s := ""
            loop 16
                s .= Format("{:02x}", NumGet(hb, A_Index - 1, "UChar"))
            return s
        }
        return NumGet(hb, 0, "Int64") . "_" . NumGet(hb, 8, "Int64")
    }
    HashKey(Buf, Off, Len) => this.Hash(Buf, Off, Len, false)
    HashHex(Buf, Off, Len) => this.Hash(Buf, Off, Len, true)
    Free() {
        if (this.hProv) {
            DllCall("advapi32\CryptReleaseContext", "Ptr", this.hProv, "UInt", 0)
            this.hProv := 0
        }
    }
    __Delete() => this.Free()
}

HashFileMd5(FilePath) {
    hProv := 0
    hHash := 0
    if (!DllCall("advapi32\CryptAcquireContextW", "Ptr*", &hProv, "Ptr", 0, "Ptr", 0, "UInt", 24, "UInt", 0xF0000000))
        return ""
    if (!DllCall("advapi32\CryptCreateHash", "Ptr", hProv, "UInt", 0x8003, "UInt", 0, "UInt", 0, "Ptr*", &hHash)) {
        DllCall("advapi32\CryptReleaseContext", "Ptr", hProv, "UInt", 0)
        return ""
    }
    f := FileOpen(FilePath, "r")
    Chunk := Buffer(1048576)
    loop {
        n := f.RawRead(Chunk, Chunk.Size)
        if (n = 0)
            break
        DllCall("advapi32\CryptHashData", "Ptr", hHash, "Ptr", Chunk.Ptr, "UInt", n, "UInt", 0)
    }
    f.Close()
    HashLen := 16
    HashBuf := Buffer(16)
    DllCall("advapi32\CryptGetHashParam", "Ptr", hHash, "UInt", 0x0002, "Ptr", HashBuf.Ptr, "UInt*", &HashLen, "UInt", 0)
    DllCall("advapi32\CryptDestroyHash", "Ptr", hHash)
    DllCall("advapi32\CryptReleaseContext", "Ptr", hProv, "UInt", 0)
    Hex := ""
    loop 16
        Hex .= Format("{:02x}", NumGet(HashBuf, A_Index - 1, "UChar"))
    return Hex
}

LoadFileBuf(Path) {
    f := FileOpen(Path, "r")
    if (!f)
        throw Error("无法打开文件: " . Path)
    Size := f.Length
    Buf := Buffer(Size)
    n := f.RawRead(Buf, Size)
    f.Close()
    if (n != Size)
        throw Error("文件读取不完整: " . Path)
    return Buf
}

WriteBufFile(Path, Buf) {
    if FileExist(Path)
        FileDelete(Path)
    f := FileOpen(Path, "w")
    n := f.RawWrite(Buf, Buf.Size)
    f.Close()
    if (n != Buf.Size)
        throw Error("文件写入不完整: " . Path)
}

; ==============================================================================
; 基线分块建表（带进度刷新）
; ==============================================================================
BuildBlockTable(A, ASize, BlockSize) {
    global g_SB
    Table := Map()
    AKeys := []
    Off := 0
    Idx := 0
    while (Off < ASize) {
        Len := Min(BlockSize, ASize - Off)
        Key := g_Md5.HashKey(A, Off, Len)
        if (!Table.Has(Key))
            Table[Key] := Off
        AKeys.Push(Key)
        Off += Len
        Idx++
        if (Mod(Idx, 1024) = 0) {
            g_SB.SetText("基线分块哈希中… " . Round(Off / 1048576, 1) . " MB")
            Sleep(3)
        }
    }
    return { Table: Table, Keys: AKeys }
}

; ==============================================================================
; 扫描目标文件：命中块链式扩展为 COPY，未命中累积为 LITERAL
; ==============================================================================
ScanNewFile(B, BSize, ATable, AKeys, BlockSize) {
    global g_SB
    Instrs := []
    Pos := 0
    LitStart := -1
    Idx := 0
    while (Pos < BSize) {
        ChunkLen := Min(BlockSize, BSize - Pos)
        Key := g_Md5.HashKey(B, Pos, ChunkLen)
        Hit := ATable.Has(Key) ? ATable[Key] : -1
        if (Hit >= 0) {
            Span := ChunkLen
            ai := (Hit // BlockSize) + 2
            NextPos := Pos + ChunkLen
            while (NextPos < BSize && ai <= AKeys.Length) {
                nLen := Min(BlockSize, BSize - NextPos)
                if (g_Md5.HashKey(B, NextPos, nLen) != AKeys[ai])
                    break
                Span += nLen
                NextPos += nLen
                ai++
            }
            if (LitStart >= 0) {
                Instrs.Push({ Type: 2, Len: Pos - LitStart, Param: 0, SrcOff: LitStart })
                LitStart := -1
            }
            Instrs.Push({ Type: 1, Len: Span, Param: Hit, SrcOff: 0 })
            Pos += Span
        } else {
            if (LitStart < 0)
                LitStart := Pos
            Pos += ChunkLen
        }
        Idx++
        if (Mod(Idx, 1024) = 0) {
            g_SB.SetText("扫描目标文件中… " . Round(Pos / 1048576, 1) . " MB")
            Sleep(3)
        }
    }
    if (LitStart >= 0)
        Instrs.Push({ Type: 2, Len: BSize - LitStart, Param: 0, SrcOff: LitStart })
    return Instrs
}

SerializeDelta(OldSize, NewSize, Instrs, B) {
    Total := 32
    for I in Instrs
        Total += 20 + (I.Type = 2 ? I.Len : 0)
    D := Buffer(Total)
    StrPut("AHKDLT01", D, 8, "CP0")
    NumPut("Int64", OldSize, D, 8)
    NumPut("Int64", NewSize, D, 16)
    NumPut("Int64", Total - 32, D, 24)
    Pos := 32
    for I in Instrs {
        NumPut("UInt", I.Type, D, Pos)
        NumPut("Int64", I.Len, D, Pos + 4)
        NumPut("Int64", I.Type = 1 ? I.Param : 0, D, Pos + 12)
        Pos += 20
        if (I.Type = 2) {
            DllCall("ntdll\RtlMoveMemory", "Ptr", D.Ptr + Pos, "Ptr", B.Ptr + I.SrcOff, "Ptr", I.Len)
            Pos += I.Len
        }
    }
    return D
}

; ==============================================================================
; 日志与状态
; ==============================================================================
Log(Text) {
    global g_EdLog
    g_EdLog.Value .= "[" . FormatTime(, "HH:mm:ss") . "] " . Text . "`r`n"
    PostMessage(0x0115, 7, 0, g_EdLog)   ; EM_SCROLL / SB_BOTTOM
}

SetStatus(Text) {
    global g_SB
    g_SB.SetText(Text == "" ? "就绪" : Text)
}

; ==============================================================================
; 主流程：生成 + 回放校验 + 配置段输出
; ==============================================================================
MakeDelta() {
    global g_Running, g_Btn, g_EdBase, g_EdNew, g_EdPrefix, g_EdResult, g_EdCfg
    if (g_Running)
        return
    BasePath := Trim(g_EdBase.Value)
    NewPath := Trim(g_EdNew.Value)
    if (BasePath == "" || NewPath == "") {
        MsgBox("请先指定基线文件与目标文件（浏览或拖放）。", "增量补丁制作工具", "Icon!")
        return
    }
    for P in [BasePath, NewPath] {
        if (!FileExist(P)) {
            MsgBox("文件不存在：`r`n" . P, "增量补丁制作工具", "Icon!")
            return
        }
    }
    g_Running := true
    g_Btn.Enabled := false
    g_EdResult.Value := ""
    g_EdCfg.Value := ""
    t0 := A_TickCount
    try {
        ; 1. 前置检查
        SetStatus("检查文件…")
        Sleep(30)
        BaseSize := FileGetSize(BasePath)
        NewSize := FileGetSize(NewPath)
        if (BaseSize == 0 || NewSize == 0)
            throw Error("文件大小为 0，无法制作增量。")
        if (BaseSize > CFG.MaxFileSize || NewSize > CFG.MaxFileSize)
            throw Error("文件超过 " . Round(CFG.MaxFileSize / 1048576) . "MB 上限，本工具不支持。")
        Log("基线: " . BasePath . " (" . Format("{:.1f} MB", BaseSize / 1048576) . ")")
        Log("目标: " . NewPath . " (" . Format("{:.1f} MB", NewSize / 1048576) . ")")

        ; 2. MD5
        SetStatus("计算文件 MD5…")
        Sleep(30)
        BaseMd5 := HashFileMd5(BasePath)
        NewMd5 := HashFileMd5(NewPath)
        if (BaseMd5 == "" || NewMd5 == "")
            throw Error("MD5 计算失败。")
        if (BaseMd5 == NewMd5)
            throw Error("两个文件内容相同（MD5 一致），无需制作增量。")
        Log("基线 MD5: " . BaseMd5)
        Log("目标 MD5: " . NewMd5)

        ; 3. 生成 delta
        SetStatus("加载文件到内存…")
        Sleep(30)
        A := LoadFileBuf(BasePath)
        B := LoadFileBuf(NewPath)
        bt := BuildBlockTable(A, BaseSize, CFG.BlockSize)
        Log("基线分块: " . bt.Keys.Length . " 块，哈希表 " . bt.Table.Count . " 项")
        Instrs := ScanNewFile(B, NewSize, bt.Table, bt.Keys, CFG.BlockSize)
        Log("指令流: " . Instrs.Length . " 条")
        D := SerializeDelta(BaseSize, NewSize, Instrs, B)
        DeltaMd5 := g_Md5.HashHex(D, 0, D.Size)
        if (!DirExist(CFG.OutDir))
            DirCreate(CFG.OutDir)
        OutPath := CFG.OutDir . "\" . DeltaMd5 . ".dlt"
        WriteBufFile(OutPath, D)
        Log("delta 已写入: " . OutPath . " (" . Format("{:.1f} KB", D.Size / 1024) . ")")

        ; 4. 回放校验（与客户端同一引擎、同一代码路径）
        SetStatus("回放校验中…")
        Sleep(30)
        TmpOut := CFG.OutDir . "\tmp_verify_" . A_TickCount . ".tmp"
        VerifyOk := false
        try {
            VerifyOk := DeltaApplyToFile(BasePath, OutPath, TmpOut)
            if (VerifyOk)
                VerifyOk := (HashFileMd5(TmpOut) == NewMd5 && FileGetSize(TmpOut) == NewSize)
        } catch {
            VerifyOk := false
        }
        try {
            if FileExist(TmpOut)
                FileDelete(TmpOut)
        }
        if (!VerifyOk)
            throw Error("回放校验失败：delta 应用后产物 MD5/大小不匹配（.dlt 文件已生成但不可用，请勿发布）")
        Log("回放校验 PASS（使用共享 DeltaApply.ahk，与客户端同源）")

        ; 5. 比例评估
        Ratio := D.Size / NewSize
        RatioText := Format("{:.2f}%", Ratio * 100)
        WarnText := ""
        if (Ratio >= CFG.BadRatio) {
            WarnText := "`r`n⚠ delta 占全量 " . RatioText . "，增量收益过低——建议不发布此增量，直接走全量。"
            Log("⚠ 比例 " . RatioText . " ≥ " . Round(CFG.BadRatio * 100) . "%，不建议发布")
        } else if (Ratio >= CFG.WarnRatio) {
            WarnText := "`r`n⚠ delta 占全量 " . RatioText . "，收益一般，发布前请评估。"
            Log("⚠ 比例 " . RatioText . " 达到警告区间")
        }

        ; 6. 组装配置段（字段与客户端 ParseDeltaPatchInfo 一一对应）
        Prefix := Trim(g_EdPrefix.Value, "/ ")
        RemoteName := (Prefix != "") ? (Prefix . "/" . DeltaMd5 . ".dlt") : (DeltaMd5 . ".dlt")
        NL := "`r`n"
        CfgText := '    "delta_patch_info": [' . NL
            . '        {' . NL
            . '            "file_name": "' . DeltaMd5 . '.dlt",' . NL
            . '            "remote_file_name": "' . RemoteName . '",' . NL
            . '            "file_md5": "' . DeltaMd5 . '",' . NL
            . '            "base_file_md5": "' . BaseMd5 . '",' . NL
            . '            "file_size": ' . D.Size . NL
            . '        }' . NL
            . '    ]'
        g_EdCfg.Value := CfgText

        ; 7. 结果汇总
        Elapsed := (A_TickCount - t0) / 1000
        ResultText := "✔ delta 已生成并通过回放校验"
            . "`r`n文件: " . OutPath . "  (" . Format("{:.1f} KB", D.Size / 1024) . ")"
            . "`r`n基线: " . SubStr(BaseMd5, 1, 16) . "…  产物: " . SubStr(NewMd5, 1, 16) . "…"
            . "`r`n比例: " . RatioText . "   指令: " . Instrs.Length . " 条   总耗时: " . Format("{:.1f}", Elapsed) . "s"
            . WarnText
        g_EdResult.Value := ResultText
        SetStatus("完成：delta 校验通过，配置段已生成")
    } catch Error as Err {
        g_EdResult.Value := "✘ 失败：" . Err.Message
        Log("✘ " . Err.Message)
        SetStatus("失败")
        MsgBox("制作失败：`r`n`r`n" . Err.Message, "增量补丁制作工具", "Icon!")
    }
    g_Running := false
    g_Btn.Enabled := true
}

; ==============================================================================
; 拖放：一次拖 1 个文件按释放位置分派；拖 2 个文件自动填基线/目标
; ==============================================================================
OnGuiDropFiles(GuiObj, GuiCtrl, FileArr, X, Y) {
    global g_EdBase, g_EdNew
    if (FileArr.Length >= 2) {
        g_EdBase.Value := FileArr[1]
        g_EdNew.Value := FileArr[2]
        Log("拖入 2 个文件：第 1 个 → 基线，第 2 个 → 目标（方向反了请点「交换」）")
        return
    }
    P := FileArr[1]
    if (IsObject(GuiCtrl) && GuiCtrl.Hwnd = g_EdBase.Hwnd)
        g_EdBase.Value := P
    else if (IsObject(GuiCtrl) && GuiCtrl.Hwnd = g_EdNew.Hwnd)
        g_EdNew.Value := P
    else {
        if (Trim(g_EdBase.Value) == "")
            g_EdBase.Value := P
        else
            g_EdNew.Value := P
    }
    Log("已填入: " . P)
}

BrowseBase(*) {
    global g_EdBase
    P := FileSelect(1, , "选择基线文件（旧 pak）", "所有文件 (*.*)")
    if (P != "")
        g_EdBase.Value := P
}

BrowseNew(*) {
    global g_EdNew
    P := FileSelect(1, , "选择目标文件（新 pak）", "所有文件 (*.*)")
    if (P != "")
        g_EdNew.Value := P
}

SwapFiles(*) {
    global g_EdBase, g_EdNew
    Tmp := g_EdBase.Value
    g_EdBase.Value := g_EdNew.Value
    g_EdNew.Value := Tmp
}

ClearAll(*) {
    global g_EdBase, g_EdNew, g_EdResult, g_EdCfg
    g_EdBase.Value := ""
    g_EdNew.Value := ""
    g_EdResult.Value := ""
    g_EdCfg.Value := ""
}

CopyCfg(*) {
    global g_EdCfg
    if (Trim(g_EdCfg.Value) == "")
        return
    A_Clipboard := g_EdCfg.Value
    SetStatus("配置段已复制到剪贴板")
}

; ==============================================================================
; GUI
; ==============================================================================
Main() {
    global g_Md5, g_EdBase, g_EdNew, g_EdPrefix, g_EdResult, g_EdCfg, g_EdLog, g_SB, g_Btn
    g_Md5 := Md5Session()
    GuiObj := Gui("+Resize", "增量补丁制作工具 — AHKDLT01")
    GuiObj.SetFont("s9", "Microsoft YaHei UI")
    GuiObj.OnEvent("DropFiles", OnGuiDropFiles)

    GuiObj.Add("Text", "x20 y23 w105 h20 Right", "基线文件(旧):")
    g_EdBase := GuiObj.Add("Edit", "x130 y20 w400 h22 ReadOnly")
    GuiObj.Add("Button", "x540 y19 w95 h25", "浏览...").OnEvent("Click", BrowseBase)

    GuiObj.Add("Text", "x20 y53 w105 h20 Right", "目标文件(新):")
    g_EdNew := GuiObj.Add("Edit", "x130 y50 w400 h22 ReadOnly")
    GuiObj.Add("Button", "x540 y49 w95 h25", "浏览...").OnEvent("Click", BrowseNew)

    GuiObj.Add("Button", "x130 y82 w75 h26", "⇄ 交换").OnEvent("Click", SwapFiles)
    GuiObj.Add("Button", "x212 y82 w75 h26", "清空").OnEvent("Click", ClearAll)
    GuiObj.Add("Text", "x310 y88 w95 h20 Right", "CDN路径前缀:")
    g_EdPrefix := GuiObj.Add("Edit", "x410 y82 w120 h22", "patches/")

    g_Btn := GuiObj.Add("Button", "x130 y122 w200 h32 Default", "开始制作增量补丁")
    g_Btn.OnEvent("Click", (*) => MakeDelta())

    g_EdResult := GuiObj.Add("Edit", "x20 y170 w620 h76 ReadOnly Multi")

    GuiObj.Add("Text", "x20 y255 w620 h18", "配置段（粘贴到 manifest 对应 replace 动作；若已有 delta_patch_info 数组，将对象并入数组）:")
    g_EdCfg := GuiObj.Add("Edit", "x20 y275 w620 h130 ReadOnly Multi -Wrap")
    GuiObj.Add("Button", "x530 y410 w110 h26", "复制配置段").OnEvent("Click", CopyCfg)

    GuiObj.Add("Text", "x20 y445 w620 h18", "运行日志:")
    g_EdLog := GuiObj.Add("Edit", "x20 y464 w620 h110 ReadOnly Multi")

    g_SB := GuiObj.Add("StatusBar", , "就绪")
    GuiObj.Show("w660 h600")
}

Main()