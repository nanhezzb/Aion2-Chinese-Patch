; ==============================================================================
; DeltaApply.ahk — AHKDLT01 增量补丁应用引擎
; 发布端回放校验与客户端应用共用本文件，保证两端行为完全一致。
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

global DELTA_MAGIC := "AHKDLT01"
global DELTA_HEADER_SIZE := 32
global DELTA_INSTR_HEADER_SIZE := 20
global DELTA_TYPE_COPY := 1
global DELTA_TYPE_LITERAL := 2

; 将整个文件读入 Buffer，失败返回空串
DeltaLoadFile(FilePath) {
    if (!FileExist(FilePath))
        return ""
    try {
        f := FileOpen(FilePath, "r")
        if (!f)
            return ""
        FileSize := f.Length
        if (FileSize <= 0) {
            f.Close()
            return ""
        }
        Buf := Buffer(FileSize)
        BytesRead := f.RawRead(Buf, FileSize)
        f.Close()
        if (BytesRead != FileSize)
            return ""
        return Buf
    } catch {
        return ""
    }
}

; 校验 delta 头部并提取三个长度字段，全部合法返回 true
DeltaValidateHeader(DeltaBuf, DeltaSize, &OldSize, &NewSize, &InstrLen) {
    global DELTA_MAGIC, DELTA_HEADER_SIZE
    if (DeltaSize < DELTA_HEADER_SIZE)
        return false
    if (StrGet(DeltaBuf.Ptr, 8, "CP0") != DELTA_MAGIC)
        return false
    OldSize := NumGet(DeltaBuf, 8, "Int64")
    NewSize := NumGet(DeltaBuf, 16, "Int64")
    InstrLen := NumGet(DeltaBuf, 24, "Int64")
    if (OldSize < 0 || NewSize < 0 || InstrLen < 0)
        return false
    if (DELTA_HEADER_SIZE + InstrLen != DeltaSize)
        return false
    return true
}

; 核心：执行指令流，把 DeltaBuf 应用到 BaseBuf 上产出 OutBuf。
; 任何格式错误或越界一律返回 false，绝不产生部分产物。
DeltaApplyBuffer(BaseBuf, BaseSize, DeltaBuf, DeltaSize, OutBuf, OutSize) {
    global DELTA_HEADER_SIZE, DELTA_INSTR_HEADER_SIZE, DELTA_TYPE_COPY, DELTA_TYPE_LITERAL
    OldSize := 0
    NewSize := 0
    InstrLen := 0
    if (!DeltaValidateHeader(DeltaBuf, DeltaSize, &OldSize, &NewSize, &InstrLen))
        return false
    if (BaseSize != OldSize || OutSize != NewSize)
        return false
    InstrEnd := DELTA_HEADER_SIZE + InstrLen
    Pos := DELTA_HEADER_SIZE
    OutPos := 0
    while (Pos < InstrEnd) {
        if (Pos + DELTA_INSTR_HEADER_SIZE > InstrEnd)
            return false
        InstrType := NumGet(DeltaBuf, Pos, "UInt")
        Len := NumGet(DeltaBuf, Pos + 4, "Int64")
        Param := NumGet(DeltaBuf, Pos + 12, "Int64")
        Pos += DELTA_INSTR_HEADER_SIZE
        if (Len < 0 || Param < 0)
            return false
        if (InstrType == DELTA_TYPE_COPY) {
            if (Param + Len > BaseSize)
                return false
            if (OutPos + Len > OutSize)
                return false
            DllCall("ntdll\RtlMoveMemory", "Ptr", OutBuf.Ptr + OutPos, "Ptr", BaseBuf.Ptr + Param, "Ptr", Len)
            OutPos += Len
        } else if (InstrType == DELTA_TYPE_LITERAL) {
            if (Pos + Len > InstrEnd)
                return false
            if (OutPos + Len > OutSize)
                return false
            DllCall("ntdll\RtlMoveMemory", "Ptr", OutBuf.Ptr + OutPos, "Ptr", DeltaBuf.Ptr + Pos, "Ptr", Len)
            Pos += Len
            OutPos += Len
        } else {
            return false
        }
    }
    return (OutPos == OutSize)
}

; 文件级入口：基线 + 增量 → 产物文件。成功 true，失败不留下产物文件。
DeltaApplyToFile(BasePath, DeltaPath, OutPath) {
    DeltaBuf := DeltaLoadFile(DeltaPath)
    if (!DeltaBuf)
        return false
    OldSize := 0
    NewSize := 0
    InstrLen := 0
    if (!DeltaValidateHeader(DeltaBuf, DeltaBuf.Size, &OldSize, &NewSize, &InstrLen))
        return false
    if (NewSize <= 0)
        return false
    BaseBuf := DeltaLoadFile(BasePath)
    if (!BaseBuf)
        return false
    if (BaseBuf.Size != OldSize)
        return false
    OutBuf := Buffer(NewSize)
    if (!DeltaApplyBuffer(BaseBuf, BaseBuf.Size, DeltaBuf, DeltaBuf.Size, OutBuf, NewSize))
        return false
    try {
        f := FileOpen(OutPath, "w")
        if (!f)
            return false
        BytesWritten := f.RawWrite(OutBuf, NewSize)
        f.Close()
        if (BytesWritten != NewSize) {
            try FileDelete(OutPath)
            return false
        }
    } catch {
        try FileDelete(OutPath)
        return false
    }
    return true
}

; 冒烟测试：构造 1KB 基线 + 手工 delta（COPY 前 512 字节 + LITERAL 16 字节），
; 应用后逐字节比对。MsgBox(DeltaSelfTest()) 应返回 PASS。
DeltaSelfTest() {
    global DELTA_MAGIC, DELTA_HEADER_SIZE, DELTA_INSTR_HEADER_SIZE, DELTA_TYPE_COPY, DELTA_TYPE_LITERAL
    BaseSize := 1024
    BaseBuf := Buffer(BaseSize)
    loop BaseSize
        NumPut("UChar", A_Index & 0xFF, BaseBuf, A_Index - 1)
    LitSize := 16
    LitData := Buffer(LitSize)
    loop LitSize
        NumPut("UChar", 0xA0 + A_Index, LitData, A_Index - 1)
    NewSize := 512 + LitSize
    InstrLen := DELTA_INSTR_HEADER_SIZE * 2 + LitSize
    DeltaBuf := Buffer(DELTA_HEADER_SIZE + InstrLen)
    StrPut(DELTA_MAGIC, DeltaBuf, 8, "CP0")
    NumPut("Int64", BaseSize, DeltaBuf, 8)
    NumPut("Int64", NewSize, DeltaBuf, 16)
    NumPut("Int64", InstrLen, DeltaBuf, 24)
    Off := DELTA_HEADER_SIZE
    NumPut("UInt", DELTA_TYPE_COPY, DeltaBuf, Off)
    NumPut("Int64", 512, DeltaBuf, Off + 4)
    NumPut("Int64", 0, DeltaBuf, Off + 12)
    Off += DELTA_INSTR_HEADER_SIZE
    NumPut("UInt", DELTA_TYPE_LITERAL, DeltaBuf, Off)
    NumPut("Int64", LitSize, DeltaBuf, Off + 4)
    NumPut("Int64", 0, DeltaBuf, Off + 12)
    Off += DELTA_INSTR_HEADER_SIZE
    DllCall("ntdll\RtlMoveMemory", "Ptr", DeltaBuf.Ptr + Off, "Ptr", LitData.Ptr, "Ptr", LitSize)
    OutBuf := Buffer(NewSize)
    if (!DeltaApplyBuffer(BaseBuf, BaseSize, DeltaBuf, DeltaBuf.Size, OutBuf, NewSize))
        return "FAIL: apply 返回 false"
    loop NewSize {
        Expected := (A_Index <= 512) ? (A_Index & 0xFF) : (0xA0 + A_Index - 512)
        if (NumGet(OutBuf, A_Index - 1, "UChar") != Expected)
            return "FAIL: 第 " . A_Index . " 字节不一致"
    }
    return "PASS"
}