#Requires AutoHotkey v2.0
#Include ".\AutoHotkey\lib\UniqueInstance.ahk"
#Include ".\AutoHotkey\lib\PathUtil.ahk"
#Include ".\AutoHotkey\Lib\WinHttpRequest.ahk"
#Include ".\AutoHotkey\lib\DownloadAsync.ahk"
#Include ".\AutoHotkey\lib\JSON.ahk"
#Include ".\AutoHotkey\lib\DeltaApply.ahk"
;@Ahk2Exe-SetName AION2 Chs Patch
;@Ahk2Exe-SetOrigFilename AION2_Chs_P.exe
;@Ahk2Exe-SetProductName AION2 Chs Patch
;@Ahk2Exe-SetDescription AION2 免费一键汉化工具
;@Ahk2Exe-SetVersion 2.3.4.0
;@Ahk2Exe-SetCopyright Copyright © 2026
;@Ahk2Exe-SetMainIcon .\AutoHotkey\icon.ico
;@Ahk2Exe-AddResource .\AutoHotkey\app.png, APP_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\steam.png, STEAM_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\steamdis.png, STEAM_DIS_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\purple.png, PURPLE_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\purpledis.png, PURPLE_DIS_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\XaoYao.png, XAOYAO_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\GuGuai.png, GUGUAI_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\AK.png, AK_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\GitHub.png, GitHub_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\WPS.png, WPS_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\QQGroup.png, QQGROUP_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\sync.png, SYNC_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\syncdis.png, SYNC_DIS_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\diag.png, DIAG_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\diagdis.png, DIAG_DIS_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\refresh.png, REFRESH_PNG
;@Ahk2Exe-AddResource .\AutoHotkey\refreshdis.png, REFRESH_DIS_PNG
;@format array_style: expand, object_style: expand

Persistent true
#SingleInstance Off
SetWorkingDir A_ScriptDir

; ==============================================================================
; GDI+ 全局初始化
; ==============================================================================
global g_pGdiToken := InitGdiplus()

InitGdiplus() {
    pToken := 0
    GdiplusStartupInput := Buffer(A_PtrSize = 8 ? 24 : 16, 0)
    NumPut("UInt", 1, GdiplusStartupInput, 0)
    DllCall("gdiplus\GdiplusStartup", "Ptr*", &pToken, "Ptr", GdiplusStartupInput, "Ptr", 0)
    return pToken
}

; ==============================================================================
; 单实例与权限保障
; ==============================================================================
UniqueInstance.Ensure(Map(
    "preferRunAsAdmin", true,
    "allowCoexist", true,
    "showReport", true
))

; ==============================================================================
; 全局常量与变量定义
; ==============================================================================
global g_ProjectName := "AION2 Chs Patch"
global g_ProjectNameSC := "AION2 免费一键汉化工具"
global g_CurrentAppVersion := "2.3.4"
global g_CurrentAppVersionString := "2.3.4"
global g_LastSeenBulletinVersion := "1.0.0.0"
global g_ConfigFile := "config.ini"
global g_AppManifestFilename := "app_manifest.json"
global g_PatchManifestFilename := "patch_manifest.json"
global g_PatchesCacheDir := "patches"
global g_RepairCacheDir := "patches\repair"
global g_DefaultPreUrl := "https://raw.githubusercontent.com/nanhezzb/Aion2-Chinese-Patch/main"
global g_DefaultProxyMirrors := [
    "https://gh-proxy.com",
    "https://cdn.gh-proxy.com",
    "https://v6.gh-proxy.org",
    "https://gp.871201.xyz",
    "https://git.820828.xyz",
    "https://github.788787.xyz",
    "https://hub.ddayh.com",
    "https://gh.996986.xyz"
]
global g_DefaultGameProcesses := []
global g_DefaultServers := []
global g_GlobalConfigData := Map()
global g_ClientUpdateData := Map()
global g_ServersConfigData := []
global g_CloudBulletinData := Map()
global g_IsLocalInitComplete := false
global g_InstallPath := ""
global g_RequestTimeoutSeconds := 30
global g_CleanPreUrl := RTrim(g_DefaultPreUrl, "/")
global g_CleanProxyMirrors := []
global g_BestDownloadPrefix := ""
global g_BestLatency := 99999
global g_MirrorProbeDone := false
global g_CurrentServer := Map()
global g_ConfigCache := {
    Settings: {
        LastServerID: 101,
        MinimizeToTray: -1
    }
}
global g_DialogCallbacks := Map()
global g_KeepTip := false
global g_DeltaTargetCheckCache := Map()
global g_IsPatching := false
global g_IsSyncing := false
global g_IsRefreshing := false
global g_HasShownInvalidatedDialog := false
global g_IsHandlingInvalidation := false
global g_WindowsOffset := 0
global g_CursorHwndMap := Map()

global LVM_FIRST := 0x1000
global LVM_GETHEADER := LVM_FIRST + 31
global LVM_SETEXTENDEDLISTVIEWSTYLE := LVM_FIRST + 54
global LVM_GETEXTENDEDLISTVIEWSTYLE := LVM_FIRST + 55
global LVS_EX_HEADERDRAGDROP := 0x00000010
global LVS_EX_FULLROWSELECT := 0x00000020
global LVS_EX_INFOTIP := 0x00000400
global LVS_EX_LABELTIP := 0x00004000
global LVS_EX_DOUBLEBUFFER := 0x00010000
global HDM_FIRST := 0x1200
global HDM_GETITEM := HDM_FIRST + 11
global HDM_SETITEM := HDM_FIRST + 12
global HDI_FORMAT := 0x0004
global HDF_SORTDOWN := 0x0200
global HDF_SORTUP := 0x0400

; 离线模式：offline.flag 仅约束冷启动的 manifest 云同步（StartCloudSync），
; 不参与打补丁/修复的下载兜底——缓存不命中就正常联网下载。
global g_OfflineFlagFile := "offline.flag"
global g_IsColdStartup := true

; ==============================================================================
; 系统托盘
; ==============================================================================
#NoTrayIcon
Tray := A_TrayMenu
Tray.Delete()
Tray.Add("显示主界面", (*) => MainGui.Show())
Tray.Add("退出", (*) => ExitApp())
Tray.Default := "显示主界面"
Tray.ClickCount := 1
A_IconHidden := false
OnMessage(0x404, MyTrayClick)

MyTrayClick(wParam, lParam, msg, hwnd) {
    if (lParam == 0x0203) {
        MainGui.Show()
    }
}
A_IconTip := g_ProjectNameSC

; ==============================================================================
; 主界面 GUI 构建
; ==============================================================================
global MainGui := Gui(, g_ProjectNameSC . " v" . g_CurrentAppVersionString . " - 安全 · 非 DLL · 非侵入式")
MainGui.SetFont("s9", "Microsoft YaHei")
global TabCtrl := MainGui.Add("Tab3", "x-1 y10 w574 h480", [
    "一键汉化",
    "免费加速器",
    "关于"
])
TabCtrl.UseTab(1)
global PicSync := MainGui.Add("Picture", "x520 y45 w24 h24 BackgroundTrans", GetImageResourceHandle(".\AutoHotkey\syncdis.png"))
AddTooltip(PicSync, "刷新以同步服务器数据。")
g_CursorHwndMap[PicSync.Hwnd] := true
MainGui.Add("GroupBox", "x15 y70 w540 h65", " 选择服务器 * ")
global ComboServerList := MainGui.Add("DropDownList", "x30 y94 w510 Choose1", [])
MainGui.Add("GroupBox", "x15 y146 w540 h105", " 游戏安装目录 * ")
global EditInstallPath := MainGui.Add("Edit", "x30 y170 w510 r1 ReadOnly", "")
global BtnScan := MainGui.Add("Button", "x295 y209 w80 h26", "自动查找")
global BtnBrowse := MainGui.Add("Button", "x388 y209 w80 h26", "手动设置")
global BtnReset := MainGui.Add("Button", "x481 y209 w60 h26 +Disabled", "重置")
MainGui.Add("GroupBox", "x15 y261 w540 h145", "使用须知 * ")
global TextExplain := MainGui.AddText("x30 y283 w510 h105", "")
RuleText := "1. 选择 AION2 的安装目录，例如 D:\Games\AION2。"
TextExplain.Value := RuleText
    . "`r`n2. 汉化后游戏内切换一下语言使汉化文件生效。"
    . "`r`n3. 如发生异常问题，使用“撤销汉化”功能，或在 PURPLE · Steam 修复文件。"
    . "`r`n PURPLE : AION2 - 游戏设置 - 检查文件。"
    . "`r`n Steam : AION2 右键点击 - 属性 - 已安装的文件 - 验证游戏文件的完整性。"
    . "`r`n4. 本工具为非 dll 侵入式的第三方扩展，使用即代表您自愿承担所有风险。"
global TextTipInfo := MainGui.Add("Text", "x16 y421 w575 +Hidden cRed", "强烈建议退出游戏再进行一键汉化、撤销汉化和修复环境操作。")
global BtnUpdate := MainGui.Add("Button", "x14 y423 w100 h30 +Hidden", "更新补丁")
global BtnChinese := MainGui.Add("Button", "x14 y423 w100 h30", "一键汉化")
global BtnRestore := MainGui.Add("Button", "x127 y423 w90 h30", "撤销汉化")
global BtnRepair := MainGui.Add("Button", "x230 y423 w75 h30", "修复环境")
AddTooltip(BtnRepair, "清理已知各种汉化补丁文件，恢复游戏默认的语言文件，等同于小范围的“验证游戏文件的完整性 / 检查文件”。", 5000)
global PicRefreshStatus := MainGui.Add("Picture", "x322 y426 w24 h24 BackgroundTrans", GetImageResourceHandle(".\AutoHotkey\refreshdis.png"))
AddTooltip(PicRefreshStatus, "检测本地补丁是否失效，刷新界面控件和补丁状态。")
g_CursorHwndMap[PicRefreshStatus.Hwnd] := true
global PicSteam := MainGui.Add("Picture", "x470 y426 w24 h24 BackgroundTrans", GetImageResourceHandle(".\AutoHotkey\steamdis.png"))
global TextSplit := MainGui.AddText("x502 y430 ccfcfcf", "l")
global PicPurple := MainGui.Add("Picture", "x515 y425 w24 h24 BackgroundTrans", GetImageResourceHandle(".\AutoHotkey\purpledis.png"))
AddTooltip(PicSteam, "点击启动 Steam 永恒之塔2。")
AddTooltip(PicPurple, "点击启动 PURPLE 永恒之塔2。")
g_CursorHwndMap[PicSteam.Hwnd] := true
g_CursorHwndMap[PicPurple.Hwnd] := true
TabCtrl.UseTab(2)
CreateCardControl(MainGui, {
    x: 15,
    y: 45,
    icon: GetImageResourceHandle(".\AutoHotkey\XaoYao.png"),
    title: "逍遥加速器",
    desc: "24 小时免费加速，支持 Steam、PURPLE、EA、Epic、暴雪等游戏平台，使用“平台加速”功能，加速平台内全部游戏（含塔2 国际服）。",
    url: "https://www.xiaoyao.co/index.htm",
    width: 541,
    height: 77,
    border: true
})
CreateCardControl(MainGui, {
    x: 15,
    y: 129,
    icon: GetImageResourceHandle(".\AutoHotkey\GuGuai.png"),
    title: "古怪加速器",
    desc: "Bilibili 搜索口令获取永久时长， 0 - 16 时免费加速，极速稳定支持全球网游。",
    url: "https://www.ggkuai.com/",
    width: 541,
    height: 77,
    border: true
})
CreateCardControl(MainGui, {
    x: 15,
    y: 213,
    icon: GetImageResourceHandle(".\AutoHotkey\AK.png"),
    title: "AK加速器",
    desc: "0 - 14 时免费加速，支持全球网游加速。",
    url: "https://www.akspeedy.com/html/invite_new/invite_download.html?inviter=3Xtkus4t",
    width: 541,
    height: 77,
    border: true
})
TabCtrl.UseTab(3)
WpsCard := CreateCardControl(MainGui, {
    x: 15,
    y: 45,
    icon: GetImageResourceHandle(".\AutoHotkey\WPS.png"),
    title: "工具更新页面",
    desc: "获取最新版汉化工具、离线包或自动挂机工具等。",
    url: "https://www.kdocs.cn/l/cf9KkRNTpqhb",
    width: 541,
    height: 77,
    border: true
})
GithubCard := CreateCardControl(MainGui, {
    x: 15,
    y: 129,
    icon: GetImageResourceHandle(".\AutoHotkey\GitHub.png"),
    title: "GitHub 项目页面",
    desc: "访问项目开源仓库，查看源代码、提交 Issue 或参与项目贡献。",
    url: "https://github.com/nanhezzb/Aion2-Chinese-Patch",
    width: 541,
    height: 77,
    border: true
})
QQGroupCard := CreateCardControl(MainGui, {
    x: 15,
    y: 213,
    icon: GetImageResourceHandle(".\AutoHotkey\QQGroup.png"),
    title: "塔2 QQ 交流群",
    desc: "1080184873 与其他玩家交流心得、反馈问题与建议。",
    url: "https://qm.qq.com/q/ckTYvz4hva",
    width: 541,
    height: 77,
    border: true
})
global Picdiag := MainGui.Add("Picture", "x515 y425 w24 h24 BackgroundTrans", GetImageResourceHandle(".\AutoHotkey\diagdis.png"))
AddTooltip(Picdiag, "点击快速生成诊断报告，排查游戏汉化失败原因。")
g_CursorHwndMap[Picdiag.Hwnd] := true
TabCtrl.UseTab(0)
global MainStatusBar := MainGui.Add("StatusBar", "")

; ==============================================================================
; 统一注册监听
; ==============================================================================
TabCtrl.OnEvent("Change", (*) => RefreshUi())
PicSync.OnEvent("Click", (*) => InitializeApp())
MainGui.OnEvent("Close", (*) => OnMainGuiClose())
ComboServerList.OnEvent("Change", (*) => SelectServer())
BtnScan.OnEvent("Click", (*) => OnScanButtonClick())
BtnBrowse.OnEvent("Click", (*) => BrowseFolder())
BtnReset.OnEvent("Click", (*) => DoResetConfig())
BtnUpdate.OnEvent("Click", (*) => DoUpdatePatch())
BtnChinese.OnEvent("Click", (*) => DoChinesePatch())
BtnRestore.OnEvent("Click", (*) => DoRestorePatch())
PicRefreshStatus.OnEvent("Click", (*) => OnPicRefreshStatusClick())
PicSteam.OnEvent("Click", (*) => LaunchPlatformUrl("steam_url", "Steam"))
PicPurple.OnEvent("Click", (*) => LaunchPlatformUrl("purple_url", "PURPLE"))
Picdiag.OnEvent("Click", (*) => OnDiagButtonClick())
BtnRepair.OnEvent("Click", (*) => OnBtnRepairClick())

; ==============================================================================
; 主窗口关闭事件逻辑处理
; ==============================================================================
OnMainGuiClose(*) {
    global g_ConfigCache
    MinimizeOption := g_ConfigCache.Settings.HasOwnProp("MinimizeToTray") ? g_ConfigCache.Settings.MinimizeToTray : -1
    if (MinimizeOption == 1) {
        MainGui.Hide()
        return true
    } else if (MinimizeOption == 0) {
        ExitApp()
        return true
    }
    ShowCloseConfirmDialog()
    return true
}

ShowCloseConfirmDialog() {
    global MainGui
    CloseGui := Gui("+Owner" . MainGui.Hwnd, "提示")
    CloseGui.SetFont("s9", "Microsoft YaHei UI")
    CloseGui.Add("Text", "x15 y20 w310 h50", "选择关闭主窗口时的默认操作。")
    ChkRemember := CloseGui.Add("Checkbox", "x15 y111 w120 h22", "记住当前的选择。")
    BtnMinimize := CloseGui.Add("Button", "x219 y107 w120 h30 Default", "隐藏到通知区域")
    BtnExit := CloseGui.Add("Button", "x352 y107 w84 h30", "直接退出")
    BtnMinimize.OnEvent("Click", MinimizeClick)
    MinimizeClick(*) {
        if (ChkRemember.Value) {
            SaveCloseChoice(1)
        }
        MainGui.Opt("-Disabled")
        CloseGui.Destroy()
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        MainGui.Hide()
    }
    BtnExit.OnEvent("Click", (*) => (
        ChkRemember.Value ? SaveCloseChoice(0) : 0,
        ExitApp()
    ))
    CloseGui.OnEvent("Close", CloseGuiClick)
    CloseGuiClick(*) {
        MainGui.Opt("-Disabled")
        CloseGui.Destroy()
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        RefreshUi()
    }
    CloseGui.Show("w450 h150")
    BtnMinimize.Focus()
    MainGui.Opt("+Disabled")
}

SaveCloseChoice(Value) {
    global g_ConfigCache, g_ConfigFile
    if (!g_ConfigCache.HasOwnProp("Settings")) {
        g_ConfigCache.Settings := {}
    }
    g_ConfigCache.Settings.MinimizeToTray := Value
    SafeIniWrite(Value, g_ConfigFile, "Settings", "MinimizeToTray")
}

; ==============================================================================
; 冷启动时缺省配置
; ==============================================================================
g_DefaultServers := NormalizeServerConfig([
    Map(
        "id", 102,
        "name", "台服",
        "display", "台服 - PURPLE",
        "keywords", [
            "AION"
        ],
        "purple_url", "--game-id A2_TW_L_GA_PURPLE",
        "patch_branches", [
            Map(
                "id", 0,
                "auther", "未知",
                "target_language", "zh-TW",
                "source", "PURPLE 繁体中文 -> 简体中文",
                "latest_patch_version", "1.0.0.3",
                "changelog", "仅支持10月28日版本",
                "release_timestamp", 1793155889,
                "actions", [
                    Map(
                        "type", "add",
                        "filename", "bg_QN3w_pakchunk999999-Windows_0_P.pak",
                        "file_name", "bg_QN3w_pakchunk999999-Windows_0_P.pak",
                        "remote_filename", "patches/bg_QN3w_pakchunk999999-Windows_0_P.pak",
                        "target_relative_path", "Aion2\Content\Paks\pakchunk999999-Windows_0_P.pak",
                        "file_md5", "576a3133a5bf7ee8efb5aa1da91e31b8",
                        "file_size", 3824365
                    )
                ]
            )
        ]
    )
])
g_ServersConfigData := g_DefaultServers
InitProxyMirrors(g_DefaultProxyMirrors)
InitializeApp()

; ==============================================================================
; 1. 初始化与应用生命周期模块
; ==============================================================================
InitializeApp() {
    global g_IsLocalInitComplete, g_IsSyncing, g_WindowsOffset, MainGui
    if (g_IsSyncing) {
        return
    }
    g_IsSyncing := true
    MainGui.Show("w570 h488")
    g_WindowsOffset := GetWindowFrameOffset(MainGui)
    RefreshUi()
    SetStatusBarText("正在初始化环境…")
    LoadLocalManifests()
    ReadConfig()
    g_IsLocalInitComplete := true
    SetStatusBarText("本地数据就绪。")
    SetTimer(StartCloudSync, -100)
}

ParseAndApplyManifest(JsonContent, IsPatchFile := false) {
    global g_ClientUpdateData, g_CloudBulletinData, g_DefaultGameProcesses, g_DefaultProxyMirrors, g_GlobalConfigData, g_ServersConfigData
    if (JsonContent == "") {
        return false
    }
    try {
        Parsed := JSON.parse(JsonContent)
        if (Type(Parsed) != "Map") {
            return false
        }
        if (Parsed.Has("client_update") && Type(Parsed["client_update"]) == "Map") {
            g_ClientUpdateData := Parsed["client_update"]
        }
        if (IsPatchFile && Parsed.Has("servers_config") && Type(Parsed["servers_config"]) == "Array") {
            g_ServersConfigData := NormalizeServerConfig(Parsed["servers_config"])
        }
        if (IsPatchFile && Parsed.Has("cloud_bulletin") && Type(Parsed["cloud_bulletin"]) == "Map") {
            g_CloudBulletinData := Parsed["cloud_bulletin"]
        }
        if (Parsed.Has("global_config") && Type(Parsed["global_config"]) == "Map") {
            g_GlobalConfigData := Parsed["global_config"]
            InitProxyMirrors(SafeGet(g_GlobalConfigData, "proxy_mirrors", g_DefaultProxyMirrors))
            if (!g_GlobalConfigData.Has("game_processes") || Type(g_GlobalConfigData["game_processes"]) != "Array") {
                g_GlobalConfigData["game_processes"] := g_DefaultGameProcesses
            }
        }
        return true
    } catch {
        return false
    }
}

LoadLocalManifests() {
    global g_AppManifestFilename, g_DefaultServers, g_PatchManifestFilename, g_ServersConfigData
    if FileExist(g_AppManifestFilename) {
        try {
            ParseAndApplyManifest(FileRead(g_AppManifestFilename, "UTF-8"), false)
        }
    }
    if FileExist(g_PatchManifestFilename) {
        try {
            if (!ParseAndApplyManifest(FileRead(g_PatchManifestFilename, "UTF-8"), true)) {
                g_ServersConfigData := g_DefaultServers
            }
        } catch {
            g_ServersConfigData := g_DefaultServers
        }
    } else {
        g_ServersConfigData := g_DefaultServers
    }
}

IsOfflineMode() {
    global g_OfflineFlagFile
    return (FileExist(PathUtil.Normalize(A_ScriptDir . "\" . g_OfflineFlagFile)) != "")
}

StartCloudSync() {
    global g_AppManifestFilename, g_ClientUpdateData, g_CleanPreUrl, g_ConfigFile, g_IsColdStartup, g_IsLocalInitComplete, g_IsSyncing, g_PatchManifestFilename, g_RequestTimeoutSeconds, MainStatusBar
    if (!g_IsLocalInitComplete) {
        return
    }
    if (g_IsColdStartup) {
        g_IsColdStartup := false
        if (IsOfflineMode()) {
            g_IsSyncing := false
            RefreshUi()
            SetStatusBarText("离线模式：已加载本地配置文件。")
            return
        }
    }
    g_IsSyncing := true
    RefreshUi()
    try {
        MainStatusBar.SetText("`t正在获取服务器配置文件…")
        BestPrefix := ""
        try {
            BestPrefix := SelectFastestMirrorNode()
        }
        Timestamp := "?t=" . DateDiff(A_NowUTC, "19700101000000", "Seconds")
        AppRelPath := g_CleanPreUrl . "/" . g_AppManifestFilename . Timestamp
        PatchRelPath := g_CleanPreUrl . "/" . g_PatchManifestFilename . Timestamp
        AppUrl := (BestPrefix != "") ? BestPrefix . "/" . AppRelPath : AppRelPath
        PatchUrl := (BestPrefix != "") ? BestPrefix . "/" . PatchRelPath : PatchRelPath
        IsAppSuccess := false
        IsPatchSuccess := false
        if (AppJson := HttpGetText(AppUrl, g_RequestTimeoutSeconds)) {
            if (ParseAndApplyManifest(AppJson, false)) {
                WriteFileAtomic(g_AppManifestFilename, AppJson)
                IsAppSuccess := true
            }
        }
        if (PatchJson := HttpGetText(PatchUrl, g_RequestTimeoutSeconds)) {
            if (ParseAndApplyManifest(PatchJson, true)) {
                WriteFileAtomic(g_PatchManifestFilename, PatchJson)
                IsPatchSuccess := true
            }
        }
        if (IsAppSuccess && IsPatchSuccess) {
            if (Type(g_ClientUpdateData) == "Map" && g_ClientUpdateData.Has("client_download_url_main") && g_ClientUpdateData["client_download_url_main"]) {
                WpsCard.SetUrl(g_ClientUpdateData["client_download_url_main"])
            }
            SafeIniWrite(DateDiff(A_NowUTC, "19700101000000", "Seconds"), g_ConfigFile, "Settings", "LastCheckTime")
            SafeIniWrite(g_RequestTimeoutSeconds, g_ConfigFile, "Settings", "RequestTimeoutSeconds")
            RefreshServerComboBox()
            SetStatusBarText("服务器配置同步成功，已更新至最新数据。")
        } else {
            SetStatusBarText("连接超时或离线，已加载本地配置文件。")
        }
        ExecuteCheckChain()
    } catch {
        SetStatusBarText("连接超时或离线，已加载本地配置文件。")
        g_IsSyncing := false
        RefreshUi()
    }
}

ExecuteCheckChain() {
    global g_ClientUpdateData, g_CloudBulletinData, g_CurrentServer, MainGui, g_IsSyncing
    CheckTasks := []
    if (Type(g_ClientUpdateData) == "Map" && g_ClientUpdateData.Count > 0) {
        CheckTasks.Push((OnNext) => CheckClientUpdate(g_ClientUpdateData, OnNext))
    }
    if (Type(g_CloudBulletinData) == "Map" && g_CloudBulletinData.Count > 0) {
        CheckTasks.Push((OnNext) => CheckBulletin(g_CloudBulletinData, OnNext))
    }
    if (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("patch_branches")) {
        CheckTasks.Push((OnNext) => CheckPatchUpdate(g_CurrentServer, OnNext))
    }
    TaskIndex := 1
    NextTask() {
        global g_IsSyncing
        if (TaskIndex <= CheckTasks.Length) {
            CurrentTask := CheckTasks[TaskIndex]
            TaskIndex++
            try {
                CurrentTask(NextTask)
            } catch {
                g_IsSyncing := false
                RefreshUi()
            }
        } else {
            g_IsSyncing := false
            RefreshUi()
        }
    }
    NextTask()
}

; ==============================================================================
; 2. 配置与缓存管理模块
; ==============================================================================
InitProxyMirrors(MirrorsArray) {
    global g_CleanProxyMirrors := []
    if (Type(MirrorsArray) == "Array") {
        for Mirror in MirrorsArray {
            StrMirror := SafeString(Mirror)
            if (StrMirror != "") {
                g_CleanProxyMirrors.Push(RTrim(StrMirror, "/"))
            }
        }
    }
}

ReadConfig() {
    global g_ConfigCache, g_ConfigFile, g_LastSeenBulletinVersion, g_ServersConfigData
    g_LastSeenBulletinVersion := SafeIniRead(g_ConfigFile, "Settings", "LastSeenBulletinVersion", "1.0.0.0")
    g_ConfigCache := {
        Settings: {
            LastServerID: SafeNumber(SafeIniRead(g_ConfigFile, "Settings", "LastServerID", 101), 101),
            MinimizeToTray: SafeNumber(SafeIniRead(g_ConfigFile, "Settings", "MinimizeToTray", -1), -1)
        }
    }
    IniSections := SafeIniReadSections(g_ConfigFile)
    if (IniSections != "") {
        loop parse, IniSections, "`n", "`r" {
            SecName := Trim(A_LoopField)
            if (SubStr(SecName, 1, 8) == "Profile_") {
                S_ID := SafeNumber(SafeIniRead(g_ConfigFile, SecName, "server_id", 0), 0)
                B_ID := SafeNumber(SafeIniRead(g_ConfigFile, SecName, "branch_id", 0), 0)
                I_Path := SafeIniRead(g_ConfigFile, SecName, "install_path", "")
                if (S_ID > 0 && I_Path != "") {
                    NormalizedIPath := PathUtil.Normalize(I_Path)
                    StandardKey := GetProfileKey(S_ID, NormalizedIPath, B_ID)
                    g_ConfigCache.%StandardKey% := {
                        ServerID: S_ID,
                        BranchID: B_ID,
                        InstallPath: NormalizedIPath,
                        IsPatched: SafeNumber(SafeIniRead(g_ConfigFile, SecName, "is_patched", 0), 0),
                        LocalPatchVersion: SafeIniRead(g_ConfigFile, SecName, "local_patch_version", ""),
                        LocalPatchBranchID: SafeNumber(SafeIniRead(g_ConfigFile, SecName, "local_patch_branch_id", B_ID), B_ID)
                    }
                }
            }
        }
    }
    for Server in g_ServersConfigData {
        Sec := "Server_" . Server["id"]
        RawSavedPath := SafeIniRead(g_ConfigFile, Sec, "install_path", "")
        SavedInstallPath := (RawSavedPath != "") ? PathUtil.Normalize(RawSavedPath) : ""
        g_ConfigCache.%Sec% := {
            InstallPath: SavedInstallPath,
            IsManualReset: SafeNumber(SafeIniRead(g_ConfigFile, Sec, "is_manual_reset", 0), 0)
        }
    }
    RefreshServerComboBox()
}

SaveAllConfig() {
    global g_ConfigCache, g_ConfigFile, g_LastSeenBulletinVersion, g_ServersConfigData
    if (g_ConfigCache.HasOwnProp("Settings")) {
        if (g_ConfigCache.Settings.HasOwnProp("LastServerID")) {
            SafeIniWrite(g_ConfigCache.Settings.LastServerID, g_ConfigFile, "Settings", "LastServerID")
        }
        if (g_ConfigCache.Settings.HasOwnProp("MinimizeToTray")) {
            SafeIniWrite(g_ConfigCache.Settings.MinimizeToTray, g_ConfigFile, "Settings", "MinimizeToTray")
        }
    }
    SafeIniWrite(g_LastSeenBulletinVersion, g_ConfigFile, "Settings", "LastSeenBulletinVersion")
    for Server in g_ServersConfigData {
        Sec := "Server_" . Server["id"]
        if (g_ConfigCache.HasOwnProp(Sec)) {
            SafeIniWrite(g_ConfigCache.%Sec%.InstallPath, g_ConfigFile, Sec, "install_path")
            SafeIniWrite(g_ConfigCache.%Sec%.IsManualReset, g_ConfigFile, Sec, "is_manual_reset")
        }
    }
    ExistingSections := SafeIniReadSections(g_ConfigFile)
    if (ExistingSections != "") {
        loop parse, ExistingSections, "`n", "`r" {
            SecName := Trim(A_LoopField)
            if (SubStr(SecName, 1, 8) == "Profile_") {
                try {
                    IniDelete(g_ConfigFile, SecName)
                }
            }
        }
    }
    WrittenProfiles := Map()
    for KeyName, ConfigObj in g_ConfigCache.OwnProps() {
        if (SubStr(KeyName, 1, 8) == "Profile_" && Type(ConfigObj) == "Object") {
            ServerID := ConfigObj.HasOwnProp("ServerID") ? ConfigObj.ServerID : 0
            BranchID := ConfigObj.HasOwnProp("BranchID") ? ConfigObj.BranchID : 1
            InstallPath := ConfigObj.HasOwnProp("InstallPath") ? ConfigObj.InstallPath : ""
            if (ServerID == 0 || InstallPath == "") {
                continue
            }
            UniqueSignature := ServerID . "|" . BranchID . "|" . StrLower(PathUtil.Normalize(InstallPath))
            if (WrittenProfiles.Has(UniqueSignature)) {
                continue
            }
            WrittenProfiles[UniqueSignature] := true
            StandardSectionName := GetProfileKey(ServerID, InstallPath, BranchID)
            SafeIniWrite(ServerID, g_ConfigFile, StandardSectionName, "server_id")
            SafeIniWrite(BranchID, g_ConfigFile, StandardSectionName, "branch_id")
            SafeIniWrite(PathUtil.Normalize(InstallPath), g_ConfigFile, StandardSectionName, "install_path")
            if ConfigObj.HasOwnProp("IsPatched") {
                SafeIniWrite(ConfigObj.IsPatched, g_ConfigFile, StandardSectionName, "is_patched")
            }
            if ConfigObj.HasOwnProp("LocalPatchVersion") {
                SafeIniWrite(ConfigObj.LocalPatchVersion, g_ConfigFile, StandardSectionName, "local_patch_version")
            }
            if ConfigObj.HasOwnProp("LocalPatchBranchID") {
                SafeIniWrite(ConfigObj.LocalPatchBranchID, g_ConfigFile, StandardSectionName, "local_patch_branch_id")
            }
        }
    }
}

GetProfileKey(ServerID, InstallPath, BranchID := 1) {
    if (InstallPath == "") {
        return ""
    }
    NormalizedPath := StrLower(PathUtil.Normalize(InstallPath))
    RawString := ServerID . "|" . NormalizedPath . "|" . BranchID
    PathHash := SubStr(HashStringMd5(RawString), 1, 8)
    return "Profile_" . ServerID . "_" . BranchID . "_" . PathHash
}

GetBackupRootDir(ServerID, InstallPath, BranchID := 1) {
    ProfileKey := GetProfileKey(ServerID, InstallPath, BranchID)
    return PathUtil.Normalize(A_ScriptDir . "\rawBackup\" . ProfileKey)
}

GetSavedBranchID() {
    global g_ConfigCache, g_CurrentServer, g_InstallPath
    ServerId := g_CurrentServer.Has("id") ? g_CurrentServer["id"] : "default"
    if (g_InstallPath != "") {
        NormalizedCurrentPath := StrLower(PathUtil.Normalize(g_InstallPath))
        for KeyName, ConfigObj in g_ConfigCache.OwnProps() {
            if (SubStr(KeyName, 1, 8) == "Profile_" && Type(ConfigObj) == "Object") {
                if (ConfigObj.HasOwnProp("ServerID") && ConfigObj.ServerID == ServerId) {
                    if (ConfigObj.HasOwnProp("InstallPath") && ConfigObj.InstallPath != "" && StrLower(PathUtil.Normalize(ConfigObj.InstallPath)) == NormalizedCurrentPath) {
                        if (ConfigObj.HasOwnProp("LocalPatchBranchID") && ConfigObj.LocalPatchBranchID > 0) {
                            return ConfigObj.LocalPatchBranchID
                        }
                    }
                }
            }
        }
        BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
        if DirExist(BackupBaseDir) {
            loop files, BackupBaseDir . "\*", "D" {
                ManifestPath := A_LoopFileFullPath . "\backup_manifest.json"
                if FileExist(ManifestPath) {
                    try {
                        Parsed := JSON.parse(FileRead(ManifestPath, "UTF-8"))
                        if (Type(Parsed) == "Map" && Parsed.Has("install_path") && Parsed.Has("branch_id")) {
                            if (StrLower(PathUtil.Normalize(Parsed["install_path"])) == NormalizedCurrentPath) {
                                return SafeNumber(Parsed["branch_id"], 1)
                            }
                        }
                    }
                }
            }
        }
    }
    Sec := "Server_" . ServerId
    return (g_ConfigCache.HasOwnProp(Sec) && Type(g_ConfigCache.%Sec%) == "Object" && g_ConfigCache.%Sec%.HasOwnProp("LocalPatchBranchID")) ? SafeNumber(g_ConfigCache.%Sec%.LocalPatchBranchID, 1) : 1
}

; ==============================================================================
; 3. 服务器、游戏路径扫描与管理模块
; ==============================================================================
RefreshServerComboBox() {
    global ComboServerList, g_ConfigCache, g_ConfigFile, g_CurrentServer, g_ServersConfigData
    DropDownOptions := []
    SavedLastId := SafeNumber(SafeIniRead(g_ConfigFile, "Settings", "LastServerID", 101), 101)
    TargetIndex := 1
    if (g_ServersConfigData.Length == 0) {
        ComboServerList.Delete()
        ComboServerList.Add([])
        g_CurrentServer := Map()
        return
    }
    loop g_ServersConfigData.Length {
        Server := g_ServersConfigData[A_Index]
        DropDownOptions.Push(Server["display"])
        if (Server["id"] == SavedLastId) {
            TargetIndex := A_Index
        }
    }
    ComboServerList.Delete()
    ComboServerList.Add(DropDownOptions)
    ComboServerList.Value := TargetIndex
    if (TargetIndex <= g_ServersConfigData.Length) {
        g_CurrentServer := g_ServersConfigData[TargetIndex]
        if (!g_ConfigCache.HasOwnProp("Settings")) {
            g_ConfigCache.Settings := {}
        }
        g_ConfigCache.Settings.LastServerID := g_CurrentServer["id"]
    }
    RefreshServerData()
    if (g_InstallPath == "") {
        AutoDetectInstallPath()
    }
}

RefreshServerData() {
    global EditInstallPath, g_ConfigCache, g_CurrentServer, g_InstallPath
    if (!g_CurrentServer.Has("id")) {
        return
    }
    Sec := "Server_" . g_CurrentServer["id"]
    UpdateServerNoticeText()
    if (!g_ConfigCache.HasOwnProp(Sec)) {
        g_ConfigCache.%Sec% := {
            InstallPath: "",
            IsManualReset: 0
        }
    }
    SavedPath := g_ConfigCache.%Sec%.InstallPath
    if (SavedPath != "") {
        NormalizedSavedPath := PathUtil.Normalize(SavedPath)
        if (DirExist(NormalizedSavedPath) && FileExist(NormalizedSavedPath . "\Aion2\Binaries\Win64\Aion2.exe")) {
            g_InstallPath := NormalizedSavedPath
            EditInstallPath.Value := NormalizedSavedPath
        } else {
            g_InstallPath := ""
            EditInstallPath.Value := ""
            g_ConfigCache.%Sec%.InstallPath := ""
            SaveAllConfig()
            ShowMessageDialog("无效的安装目录配置，重新选择正确的安装目录。。")
        }
    } else {
        g_InstallPath := ""
        EditInstallPath.Value := ""
    }
    RefreshUi()
}

SelectServer() {
    global ComboServerList, g_ConfigCache, g_CurrentServer, g_InstallPath, g_ServersConfigData
    if (ComboServerList.Value <= 0 || ComboServerList.Value > g_ServersConfigData.Length) {
        return
    }
    g_CurrentServer := g_ServersConfigData[ComboServerList.Value]
    if (!g_ConfigCache.HasOwnProp("Settings")) {
        g_ConfigCache.Settings := {}
    }
    g_ConfigCache.Settings.LastServerID := g_CurrentServer["id"]
    SaveAllConfig()
    RefreshServerData()
    SetStatusBarText("已切换至 " . g_CurrentServer["name"] . " 配置。")
    if (g_InstallPath == "") {
        AutoDetectInstallPath()
    }
}

SetInstallPath(NewPath, IsManualReset := 0) {
    global BtnChinese, EditInstallPath, g_ConfigCache, g_CurrentServer, g_InstallPath
    Sec := "Server_" . g_CurrentServer["id"]
    NewPathNormalized := (NewPath != "") ? PathUtil.Normalize(NewPath) : ""
    g_InstallPath := NewPathNormalized
    EditInstallPath.Value := NewPathNormalized
    if (!g_ConfigCache.HasOwnProp(Sec)) {
        g_ConfigCache.%Sec% := {}
    }
    g_ConfigCache.%Sec%.InstallPath := NewPathNormalized
    g_ConfigCache.%Sec%.IsManualReset := IsManualReset
    SaveAllConfig()
    RefreshUi()
}

AutoDetectInstallPath() {
    global g_ConfigCache, g_CurrentServer
    SectionName := "Server_" . g_CurrentServer["id"]
    if (g_ConfigCache.HasOwnProp(SectionName) && Type(g_ConfigCache.%SectionName%) == "Object" && g_ConfigCache.%SectionName%.HasOwnProp("IsManualReset") && g_ConfigCache.%SectionName%.IsManualReset == 1) {
        return
    }
    ValidGames := GetValidGamePaths()
    if (ValidGames.Length == 1) {
        SelectedFolder := ValidGames[1].GameInstallPath
        SetInstallPath(SelectedFolder, 0)
        SetStatusBarText("已自动识别并设置安装目录。")
    }
}

OnScanButtonClick() {
    global g_CurrentServer
    ValidGames := GetValidGamePaths()
    if (ValidGames.Length >= 1) {
        ShowMultiPathDialog(ValidGames, HandleScanPathSelected)
    } else {
        ShowMessageDialog("未检测到有效的安装目录，通过[浏览…]按钮手动指定。")
    }
}

HandleScanPathSelected(SelectedFolder) {
    global g_CurrentServer
    if (SelectedFolder != "") {
        SetInstallPath(SelectedFolder, 0)
        SetStatusBarText("AION2 " . g_CurrentServer["name"] . "安装目录设置成功。")
    }
}

DoResetConfig(*) {
    global g_CurrentServer
    SetInstallPath("", 1)
    SetStatusBarText("AION2 " . g_CurrentServer["name"] . "安装目录已重置。")
}

BrowseFolder(*) {
    global EditInstallPath, g_CurrentServer
    SelectedFolder := FileSelect("D", EditInstallPath.Value, "选择 AION2 " . g_CurrentServer["name"] . "安装目录：")
    if (SelectedFolder == "") {
        RefreshUi()
        return
    }
    NormalizedSelectedFolder := PathUtil.Normalize(SelectedFolder)
    if (!FileExist(NormalizedSelectedFolder . "\Aion2\Binaries\Win64\Aion2.exe")) {
        ShowMessageDialog("所选目录中没有主程序 Aion2.exe，重新选择正确的安装目录。")
        return
    }
    SetInstallPath(NormalizedSelectedFolder, 0)
    SetStatusBarText("AION2 " . g_CurrentServer["name"] . "安装目录设置成功。")
}

UpdateServerNoticeText() {
    global g_CurrentServer, TextExplain
    ServerName := g_CurrentServer["name"]
    RuleText := "1. 选择 AION2 " . ServerName . " 的安装目录，" . ((g_CurrentServer["id"] == 102) ? "例如 D:\Games\AION2_TW。" : "例如 D:\Games\AION2。")
    TextExplain.Value := RuleText
        . "`r`n2. 汉化后游戏内切换一下语言，选择" . ((g_CurrentServer["id"] == 102) ? "“繁体中文”" : "对应的语言") . "使汉化文件生效。"
        . "`r`n3. 如发生异常问题，使用“撤销汉化”功能，或在 PURPLE · Steam 修复文件。"
        . "`r`n PURPLE : AION2 - 游戏设置 - 检查文件。"
        . "`r`n Steam : AION2 - 属性 - 已安装的文件 - 验证游戏文件的完整性。"
        . "`r`n4. 本工具为非 dll 侵入式的第三方扩展，使用即代表您自愿承担所有风险。"
}

GetValidGamePaths() {
    global g_CurrentServer
    Keywords := (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("keywords")) ? g_CurrentServer["keywords"] : [
        "AION"
    ]
    RawDetectedGames := []
    RawDetectedGames.Push(ScanGamesFromUninstallReg(Keywords)*)
    RawDetectedGames.Push(ScanGamesFromPlayNcReg()*)
    RawDetectedGames.Push(ScanGamesFromSteam()*)
    ValidGames := []
    for GameInfo in RawDetectedGames {
        NormalizedInstallPath := PathUtil.Normalize(GameInfo.GameInstallPath)
        if (FileExist(NormalizedInstallPath . "\Aion2\Binaries\Win64\Aion2.exe")) {
            IsDuplicatePath := false
            for ExistingGame in ValidGames {
                if (StrLower(ExistingGame.GameInstallPath) == StrLower(NormalizedInstallPath)) {
                    IsDuplicatePath := true
                    break
                }
            }
            if (!IsDuplicatePath) {
                GameInfo.GameInstallPath := NormalizedInstallPath
                ValidGames.Push(GameInfo)
            }
        }
    }
    return ValidGames
}

SafeRegRead(KeyPath, ValueName := "") {
    try {
        return RegRead(KeyPath, ValueName)
    } catch {
        return ""
    }
}

IsKeywordMatch(DisplayName, Keywords) {
    if (Type(Keywords) != "Array" || Keywords.Length == 0) {
        return true
    }
    for Keyword in Keywords {
        StrKw := SafeString(Keyword)
        if (StrKw != "" && InStr(DisplayName, StrKw)) {
            return true
        }
    }
    return false
}

ScanGamesFromUninstallReg(KeywordArray := []) {
    SystemUninstallRoot := "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"
    UserUninstallRoot := "HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Uninstall"
    MatchedGameList := []
    TryAddUninstallEntry(FullKey, RegName, DisplayName, RawInstallPath) {
        if (RawInstallPath == "") {
            return
        }
        CleanPath := PathUtil.Normalize(RawInstallPath)
        CleanPathLower := StrLower(CleanPath)
        for ExistingGame in MatchedGameList {
            if (StrLower(ExistingGame.GameInstallPath) == CleanPathLower) {
                return
            }
        }
        MatchedGameList.Push({
            FullRegistryPath: FullKey,
            RegistryKeyName: RegName,
            SoftwareDisplayName: DisplayName,
            GameInstallPath: CleanPath,
            ScanMethod: "reg_uninstall"
        })
    }
    SetRegView 64
    loop reg, SystemUninstallRoot, "K" {
        CurrentFullKey := A_LoopRegKey . "\" . A_LoopRegName
        CurrentDisplayName := SafeRegRead(CurrentFullKey, "DisplayName")
        if (CurrentDisplayName != "" && IsKeywordMatch(CurrentDisplayName, KeywordArray)) {
            CurrentInstallPath := SafeRegRead(CurrentFullKey, "InstallLocation")
            TryAddUninstallEntry(CurrentFullKey, A_LoopRegName, CurrentDisplayName, CurrentInstallPath)
        }
    }
    SetRegView 32
    loop reg, SystemUninstallRoot, "K" {
        CurrentFullKey := A_LoopRegKey . "\" . A_LoopRegName
        CurrentDisplayName := SafeRegRead(CurrentFullKey, "DisplayName")
        if (CurrentDisplayName != "" && IsKeywordMatch(CurrentDisplayName, KeywordArray)) {
            CurrentInstallPath := SafeRegRead(CurrentFullKey, "InstallLocation")
            DisplayKeyString := RegExReplace(CurrentFullKey, "i)^HKEY_LOCAL_MACHINE\\SOFTWARE\\", "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\")
            TryAddUninstallEntry(DisplayKeyString, A_LoopRegName, CurrentDisplayName, CurrentInstallPath)
        }
    }
    SetRegView "Default"
    loop reg, UserUninstallRoot, "K" {
        CurrentFullKey := A_LoopRegKey . "\" . A_LoopRegName
        CurrentDisplayName := SafeRegRead(CurrentFullKey, "DisplayName")
        if (CurrentDisplayName != "" && IsKeywordMatch(CurrentDisplayName, KeywordArray)) {
            CurrentInstallPath := SafeRegRead(CurrentFullKey, "InstallLocation")
            TryAddUninstallEntry(CurrentFullKey, A_LoopRegName, CurrentDisplayName, CurrentInstallPath)
        }
    }
    return MatchedGameList
}

ScanGamesFromPlayNcReg() {
    SystemPlayNcRoot := "HKEY_LOCAL_MACHINE\SOFTWARE\plaync"
    UserPlayNcRoot := "HKEY_CURRENT_USER\SOFTWARE\plaync"
    MatchedGameList := []
    TryAddPlayNcEntry(FullKey, RegName, RawInstallPath) {
        if (RawInstallPath == "") {
            return
        }
        CleanPath := PathUtil.Normalize(RawInstallPath)
        CleanPathLower := StrLower(CleanPath)
        for ExistingGame in MatchedGameList {
            if (StrLower(ExistingGame.GameInstallPath) == CleanPathLower) {
                return
            }
        }
        MatchedGameList.Push({
            FullRegistryPath: FullKey,
            RegistryKeyName: RegName,
            SoftwareDisplayName: RegName,
            GameInstallPath: CleanPath,
            ScanMethod: "reg_plaync"
        })
    }
    SetRegView 64
    loop reg, SystemPlayNcRoot, "K" {
        CurrentFullKey := A_LoopRegKey . "\" . A_LoopRegName
        CurrentInstallPath := SafeRegRead(CurrentFullKey, "BaseDir")
        TryAddPlayNcEntry(CurrentFullKey, A_LoopRegName, CurrentInstallPath)
    }
    SetRegView 32
    loop reg, SystemPlayNcRoot, "K" {
        CurrentFullKey := A_LoopRegKey . "\" . A_LoopRegName
        CurrentInstallPath := SafeRegRead(CurrentFullKey, "BaseDir")
        DisplayKeyString := RegExReplace(CurrentFullKey, "i)^HKEY_LOCAL_MACHINE\\SOFTWARE\\", "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\")
        TryAddPlayNcEntry(DisplayKeyString, A_LoopRegName, CurrentInstallPath)
    }
    SetRegView "Default"
    loop reg, UserPlayNcRoot, "K" {
        CurrentFullKey := A_LoopRegKey . "\" . A_LoopRegName
        CurrentInstallPath := SafeRegRead(CurrentFullKey, "BaseDir")
        TryAddPlayNcEntry(CurrentFullKey, A_LoopRegName, CurrentInstallPath)
    }
    return MatchedGameList
}

ScanGamesFromSteam() {
    SystemSteamRoot := "HKEY_LOCAL_MACHINE\SOFTWARE\Valve\Steam"
    UserSteamRoot := "HKEY_CURRENT_USER\Software\Valve\Steam"
    MatchedGameList := []
    SteamInstallPaths := []
    TryAddSteamPath(FullKey, RawInstallPath) {
        if (RawInstallPath == "") {
            return
        }
        CleanPath := PathUtil.Normalize(RawInstallPath)
        if !DirExist(CleanPath) {
            return
        }
        CleanPathLower := StrLower(CleanPath)
        for ExistingItem in SteamInstallPaths {
            if (StrLower(ExistingItem.Path) == CleanPathLower) {
                return
            }
        }
        SteamInstallPaths.Push({
            Path: CleanPath,
            Key: FullKey
        })
    }
    SetRegView 64
    TryAddSteamPath(SystemSteamRoot, SafeRegRead(SystemSteamRoot, "InstallPath"))
    SetRegView 32
    WowKey := RegExReplace(SystemSteamRoot, "i)^HKEY_LOCAL_MACHINE\\SOFTWARE\\", "HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\")
    TryAddSteamPath(WowKey, SafeRegRead(WowKey, "InstallPath"))
    SetRegView "Default"
    TryAddSteamPath(UserSteamRoot, SafeRegRead(UserSteamRoot, "SteamPath"))
    SetRegView "Default"
    if (SteamInstallPaths.Length == 0) {
        return MatchedGameList
    }
    LibraryPaths := []
    TryAddLibraryPath(RawPath, SourceKey := "") {
        if (RawPath == "") {
            return
        }
        CleanRaw := StrReplace(RawPath, "\\", "\")
        CleanRaw := StrReplace(CleanRaw, '\"', '"')
        if (InStr(CleanRaw, "`n") || InStr(CleanRaw, "`r")) {
            return
        }
        CleanPath := PathUtil.Normalize(CleanRaw)
        if !DirExist(CleanPath) {
            return
        }
        CleanPathLower := StrLower(CleanPath)
        for ExistingItem in LibraryPaths {
            if (StrLower(ExistingItem.Path) == CleanPathLower) {
                return
            }
        }
        LibraryPaths.Push({
            Path: CleanPath,
            Key: SourceKey
        })
    }
    for SteamItem in SteamInstallPaths {
        TryAddLibraryPath(SteamItem.Path, SteamItem.Key)
        LibraryFoldersFile := SteamItem.Path . "\steamapps\libraryfolders.vdf"
        if FileExist(LibraryFoldersFile) {
            try {
                VdfContent := FileRead(LibraryFoldersFile, "UTF-8")
                RegExPattern := 'i)"path"[\t ]+"((?:[^"\\]|\\.)*)"'
                Pos := 1
                while (Pos := RegExMatch(VdfContent, RegExPattern, &Match, Pos)) {
                    TryAddLibraryPath(Match[1], SteamItem.Key)
                    Pos += Match.Len(0)
                }
            }
        }
    }
    for LibItem in LibraryPaths {
        SteamAppsCommon := RTrim(LibItem.Path, "\/") . "\steamapps\common"
        if DirExist(SteamAppsCommon) {
            loop files, SteamAppsCommon . "\*", "D" {
                FolderName := A_LoopFileName
                FullGamePath := PathUtil.Normalize(A_LoopFileFullPath)
                CleanPathLower := StrLower(FullGamePath)
                IsDuplicatePath := false
                for ExistingGame in MatchedGameList {
                    if (StrLower(ExistingGame.GameInstallPath) == CleanPathLower) {
                        IsDuplicatePath := true
                        break
                    }
                }
                if (!IsDuplicatePath) {
                    MatchedGameList.Push({
                        FullRegistryPath: LibItem.Key,
                        RegistryKeyName: FolderName,
                        SoftwareDisplayName: FolderName,
                        GameInstallPath: FullGamePath,
                        ScanMethod: "steam_library"
                    })
                }
            }
        }
    }
    return MatchedGameList
}

; ==============================================================================
; 4. 补丁核心业务逻辑模块
; ==============================================================================
GetLocalPatchInfo() {
    global g_ConfigCache, g_CurrentServer, g_InstallPath, g_HasShownInvalidatedDialog
    DefaultResult := Map("isPatched", 0, "localVersion", "", "branchId", 1, "profileKey", "", "isInvalidated", false)
    if (g_InstallPath == "" || !DirExist(g_InstallPath) || !g_CurrentServer.Has("id")) {
        return DefaultResult
    }
    ServerId := g_CurrentServer["id"]
    NormalizedCurrentPath := StrLower(PathUtil.Normalize(g_InstallPath))
    MatchedProfileKey := ""
    MatchedBranchId := 1
    MatchedLocalVersion := ""
    BackupRootDir := ""
    ManifestPath := ""
    for KeyName, ConfigObj in g_ConfigCache.OwnProps() {
        if (SubStr(KeyName, 1, 8) == "Profile_" && Type(ConfigObj) == "Object") {
            if (ConfigObj.HasOwnProp("ServerID") && ConfigObj.ServerID == ServerId) {
                if (ConfigObj.HasOwnProp("InstallPath") && ConfigObj.InstallPath != "" && StrLower(PathUtil.Normalize(ConfigObj.InstallPath)) == NormalizedCurrentPath) {
                    TestBackupDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup\" . KeyName)
                    IsPatchedByBackup := (DirExist(TestBackupDir) && FileExist(TestBackupDir . "\backup_manifest.json"))
                    IsPatchedByConfig := (ConfigObj.HasOwnProp("IsPatched") && ConfigObj.IsPatched == 1)
                    if (IsPatchedByBackup || IsPatchedByConfig) {
                        MatchedProfileKey := KeyName
                        MatchedBranchId := ConfigObj.HasOwnProp("LocalPatchBranchID") ? ConfigObj.LocalPatchBranchID : 1
                        MatchedLocalVersion := ConfigObj.HasOwnProp("LocalPatchVersion") ? ConfigObj.LocalPatchVersion : ""
                        BackupRootDir := TestBackupDir
                        ManifestPath := BackupRootDir . "\backup_manifest.json"
                        break
                    }
                }
            }
        }
    }
    if (MatchedProfileKey == "") {
        BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
        if DirExist(BackupBaseDir) {
            loop files, BackupBaseDir . "\*", "D" {
                TestManifest := A_LoopFileFullPath . "\backup_manifest.json"
                if FileExist(TestManifest) {
                    try {
                        Parsed := JSON.parse(FileRead(TestManifest, "UTF-8"))
                        if (Type(Parsed) == "Map" && Parsed.Has("install_path")) {
                            if (StrLower(PathUtil.Normalize(Parsed["install_path"])) == NormalizedCurrentPath) {
                                MatchedProfileKey := A_LoopFileName
                                MatchedBranchId := Parsed.Has("branch_id") ? SafeNumber(Parsed["branch_id"], 1) : 1
                                MatchedLocalVersion := Parsed.Has("patch_version") ? SafeString(Parsed["patch_version"]) : ""
                                BackupRootDir := PathUtil.Normalize(A_LoopFileFullPath)
                                ManifestPath := TestManifest
                                break
                            }
                        }
                    }
                }
            }
        }
    }
    if (MatchedProfileKey == "" && ManifestPath == "") {
        return DefaultResult
    }
    if (MatchedLocalVersion == "" && FileExist(ManifestPath)) {
        try {
            Parsed := JSON.parse(FileRead(ManifestPath, "UTF-8"))
            if (Type(Parsed) == "Map" && Parsed.Has("patch_version")) {
                MatchedLocalVersion := SafeString(Parsed["patch_version"])
            }
        }
    }
    IsInvalidated := false
    if (!FileExist(ManifestPath)) {
        IsInvalidated := true
    } else {
        ActionsArray := []
        try {
            ParsedManifest := JSON.parse(FileRead(ManifestPath, "UTF-8"))
            if (Type(ParsedManifest) == "Map" && ParsedManifest.Has("actions") && Type(ParsedManifest["actions"]) == "Array") {
                ActionsArray := ParsedManifest["actions"]
            }
        } catch {
            IsInvalidated := true
        }
        if (!IsInvalidated && ActionsArray.Length == 0) {
            IsInvalidated := true
        }
        if (!IsInvalidated) {
            loop ActionsArray.Length {
                Act := ActionsArray[A_Index]
                RelPath := SafeGet(Act, "target_relative_path", "")
                if (RelPath == "" || InStr(RelPath, "..")) {
                    continue
                }
                ActType := SafeString(SafeGet(Act, "type", "add"), "add")
                TargetPath := ResolveTargetPath(RelPath)
                ExpectedMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
                if (ActType == "run") {
                    if (!FileExist(TargetPath)) {
                        IsInvalidated := true
                        break
                    }
                } else if (ActType == "add") {
                    if (!FileExist(TargetPath)) {
                        IsInvalidated := true
                        break
                    }
                } else if (ActType == "replace") {
                    if (!FileExist(TargetPath)) {
                        IsInvalidated := true
                        break
                    }
                    ; [IG] ignore_verify: true 的动作（游戏运行时会写入配置的 ini 类文件）跳过 MD5 对比，
                    ; 仅保留存在性检查——游戏写回配置改变文件内容属正常状态，不应判失效、不应误清备份目录。
                    ; 修复环境与覆盖链路不受此参数影响（仍按 MD5 正常恢复）。
                    if (!SafeBool(SafeGet(Act, "ignore_verify", false)) && ExpectedMd5 != "" && ExpectedMd5 != "d41d8cd98f00b204e9800998ecf8427e") {
                        if (HashFileMd5(TargetPath) != ExpectedMd5) {
                            IsInvalidated := true
                            break
                        }
                    }
                } else if (ActType == "delete") {
                    if (FileExist(TargetPath)) {
                        IsInvalidated := true
                        break
                    }
                } else if (ActType == "remove") {
                    if (FileExist(TargetPath)) {
                        IsInvalidated := true
                        break
                    }
                }
            }
        }
    }
    if (IsInvalidated) {
        if (MatchedProfileKey != "" && g_ConfigCache.HasOwnProp(MatchedProfileKey)) {
            g_ConfigCache.%MatchedProfileKey%.IsPatched := 0
            g_ConfigCache.%MatchedProfileKey%.LocalPatchVersion := ""
            g_ConfigCache.%MatchedProfileKey%.LocalPatchBranchID := 0
        }
        SaveAllConfig()
        ; 失效统一处理：杀残留进程、清理匹配备份、重置状态并提示用户。
        ; 函数内置重入防抖与弹窗防重，启动链/刷新/切Tab/撤销等多入口重复触发不会重复执行。
        HandlePatchInvalidated(false)
        return Map("isPatched", 0, "localVersion", "", "branchId", MatchedBranchId, "profileKey", MatchedProfileKey, "isInvalidated", true)
    }
    ; 补丁有效时重新武装失效提示：新打补丁后再次失效可再次弹窗
    g_HasShownInvalidatedDialog := false
    return Map("isPatched", 1, "localVersion", MatchedLocalVersion, "branchId", MatchedBranchId, "profileKey", MatchedProfileKey, "isInvalidated", false)
}

; ==============================================================================
; 补丁失效统一处理：杀残留进程 + 清理匹配备份 + 重置状态 + 用户通知
; 触发点收口在 GetLocalPatchInfo 的失效分支，一处覆盖全部入口
; ==============================================================================
HandlePatchInvalidated(IsSilent := false) {
    global g_HasShownInvalidatedDialog, g_IsHandlingInvalidation, g_InstallPath, g_ConfigCache
    if (g_IsHandlingInvalidation) {
        return
    }
    g_IsHandlingInvalidation := true
    try {
        NormalizedInstallPath := PathUtil.Normalize(g_InstallPath)
        if (NormalizedInstallPath == "") {
            return
        }
        ; 1. 杀掉补丁遗留的依赖进程（备份清单删除前先读，run 目标可被定位）
        try {
            KillProcessByFullPath()
        }
        ; 2. 清理 rawBackup 下与当前安装路径匹配的全部备份目录
        BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
        if DirExist(BackupBaseDir) {
            loop files, BackupBaseDir . "\*", "D" {
                TestManifest := A_LoopFileFullPath . "\backup_manifest.json"
                if FileExist(TestManifest) {
                    try {
                        Parsed := JSON.parse(FileRead(TestManifest, "UTF-8"))
                        if (Type(Parsed) == "Map" && Parsed.Has("install_path")) {
                            if (StrLower(PathUtil.Normalize(Parsed["install_path"])) == StrLower(NormalizedInstallPath)) {
                                ; [E3] 强制删除（递归清只读），静默路径下避免只读备份静默残留
                                ForceDeleteDirectory(A_LoopFileFullPath)
                            }
                        }
                    }
                }
            }
        }
        ; 3. 重置当前安装路径全部 Profile 的汉化状态（跨分支/跨服务器全清）
        for KeyName, ConfigObj in g_ConfigCache.OwnProps() {
            if (SubStr(KeyName, 1, 8) == "Profile_" && Type(ConfigObj) == "Object") {
                if (ConfigObj.HasOwnProp("InstallPath") && ConfigObj.InstallPath != "") {
                    if (StrLower(PathUtil.Normalize(ConfigObj.InstallPath)) == StrLower(NormalizedInstallPath)) {
                        ConfigObj.IsPatched := 0
                        ConfigObj.LocalPatchVersion := ""
                        ConfigObj.LocalPatchBranchID := 0
                    }
                }
            }
        }
        SaveAllConfig()
        ; 4. 刷新界面，按钮回落到"一键汉化"可用状态
        RefreshUi()
        ; 5. 通知用户（每次会话最多弹一次，避免启动链与手动刷新重复弹窗）
        if (!IsSilent && !g_HasShownInvalidatedDialog) {
            g_HasShownInvalidatedDialog := true
            ShowInvalidatedNoticeDialog()
        }
    } finally {
        g_IsHandlingInvalidation := false
    }
}

ShowInvalidatedNoticeDialog() {
    global g_DialogCallbacks, MainGui, g_IsPatching
    MsgId := 1005
    NoticeGui := Gui("+Owner" . MainGui.Hwnd, "汉化补丁失效")
    NoticeGui.SetFont("s9", "Microsoft YaHei UI")
    NoticeText := "检测到汉化补丁已失效，多为游戏更新后文件被新版本替换。`r`n`r`n"
        . "已自动清理本地补丁状态与备份文件。`r`n`r`n"
        . "请任选其一恢复游戏默认语言：`r`n"
        . "1. 点击本工具【修复环境】按钮自动修复；`r`n"
        . "2. PURPLE : AION2 - 游戏设置 - 检查文件；`r`n"
        . "3. Steam : AION2 右键点击 - 属性 - 已安装的文件 - 验证游戏文件的完整性。`r`n`r`n"
        . "修复完成后可重新一键汉化。"
    NoticeGui.Add("Text", "x15 y15 w420 h200", NoticeText)
    BtnConfirm := NoticeGui.Add("Button", "x336 y232 w100 h30 Default", "确认")
    CloseDialog(*) {
        g_IsPatching := false
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        NoticeGui.Destroy()
        RefreshUi()
    }
    g_DialogCallbacks[MsgId] := CloseDialog
    BtnConfirm.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 1, , MainGui.Hwnd))
    NoticeGui.OnEvent("Close", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    NoticeGui.Show("w450 h275")
    BtnConfirm.Focus()
    MainGui.Opt("+Disabled")
}

GetPatchUpdates(ServerMap) {
    UpdatesList := []
    if (Type(ServerMap) != "Map" || !ServerMap.Has("patch_branches")) {
        return UpdatesList
    }
    LocalInfo := GetLocalPatchInfo()
    if (LocalInfo["isPatched"] == 0 || LocalInfo["localVersion"] == "") {
        return UpdatesList
    }
    for Branch in ServerMap["patch_branches"] {
        BranchId := Branch["id"]
        if (BranchId == LocalInfo["branchId"]) {
            LatestVer := Branch.Has("latest_patch_version") ? SafeString(Branch["latest_patch_version"]) : "1.0.0.0"
            if (VerCompare(LatestVer, LocalInfo["localVersion"]) > 0) {
                UpdatesList.Push({
                    Branch: Branch,
                    LocalVersion: LocalInfo["localVersion"],
                    LatestVersion: LatestVer
                })
            }
        }
    }
    return UpdatesList
}

CheckPatchUpdate(ServerMap, OnComplete := "") {
    global g_IsPatching
    if (Type(ServerMap) != "Map" || !ServerMap.Has("patch_branches")) {
        if (OnComplete) {
            OnComplete()
        }
        return
    }
    UpdatesList := GetPatchUpdates(ServerMap)
    if (UpdatesList.Length > 0 && !g_IsPatching) {
        DialogCallback(selected) {
            if (selected) {
                g_IsPatching := true
                RefreshUi()
                HandleUpdateBranchSelected(selected)
            }
            if (OnComplete) {
                OnComplete()
            }
        }
        ShowMultiBranchDialog(UpdatesList, DialogCallback, true)
    } else {
        if (OnComplete) {
            OnComplete()
        }
    }
}

DoChinesePatch(*) {
    global BtnChinese, g_CurrentServer, g_InstallPath, g_IsPatching
    g_IsPatching := true
    RefreshUi()
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        ShowMessageDialog("确认 AION2 游戏安装目录。")
        return
    }
    Branches := g_CurrentServer["patch_branches"]
    if (Branches.Length == 0) {
        ShowMessageDialog("未发现有效的汉化补丁数据。")
        return
    }
    ShowMultiBranchDialog(Branches, HandleChineseBranchSelected, false)
}

HandleChineseBranchSelected(SelectedBranch) {
    if (!SelectedBranch) {
        return
    }
    ExecuteChinesePatch(SelectedBranch, false)
}

ExecuteChinesePatch(PatchBranch, IsUpdate := false) {
    try {
        KillProcessByFullPath()
        if (IsUpdate) {
            DoRestorePatchInternal(true)
        }
        ActionsArray := PatchBranch["actions"]
        if (ActionsArray.Length == 0) {
            ShowMessageDialog(IsUpdate ? "更新汉化补丁操作执行失败：`r`n`r`n未发现有效的汉化补丁执行方案。" : "未发现有效的汉化补丁执行方案。")
            return
        }
        BranchId := PatchBranch["id"]
        ; ── 增量基线预检（只读）：仅对配置了 delta_patch_info 的 replace 动作做基线校验；
        ; 目标文件 MD5 计入缓存供后续链路复用（未覆盖路径现算回填）；
        ; 未配置增量的动作无论本机状态如何均走全量覆盖，不触发 MsgId 1006
        SetStatusBarText("正在校验本地补丁文件基线…")
        Anomalies := PrecheckPatchBranch(ActionsArray)
        SetStatusBarText()
        if (Anomalies.Length > 0) {
            ContextMap := Map("branch", PatchBranch, "actions", ActionsArray, "branchId", BranchId, "isUpdate", IsUpdate)
            ShowDeltaMismatchDialog(Anomalies, ContextMap)
            return
        }
        HasAnyInstalled := false
        for Act in ActionsArray {
            RelPath := SafeGet(Act, "target_relative_path", "")
            if InStr(RelPath, "..") {
                continue
            }
            ActType := Act.Has("type") ? Act["type"] : "add"
            TargetMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
            if (ActType != "add" && ActType != "replace" && ActType != "run") {
                continue
            }
            TargetPath := ResolveTargetPath(RelPath)
            if FileExist(TargetPath) {
                if (ActType == "replace") {
                    ; 复用预检 MD5 缓存，避免文件二次哈希
                    if (TargetMd5 != "" && GetLocalTargetMd5Cached(TargetPath) == TargetMd5) {
                        HasAnyInstalled := true
                        break
                    }
                } else if (ActType == "add") {
                    HasAnyInstalled := true
                    break
                }
            }
        }
        if (HasAnyInstalled && !IsUpdate) {
            ContextMap := Map("branch", PatchBranch, "actions", ActionsArray, "branchId", BranchId, "isUpdate", IsUpdate)
            ShowConfirmDialog("检测到汉化补丁文件，是否直接覆盖？", (IsConfirmed) => HandleOverlapConfirmation(IsConfirmed, ContextMap))
        } else {
            ApplyPatchBranch(PatchBranch, ActionsArray, BranchId, IsUpdate)
        }
    } catch Error as Err {
        ErrMsg := IsUpdate ? ("更新汉化补丁操作执行失败：`r`n`r`n" . Err.Message) : ("汉化发生未知错误：`r`n`r`n" . Err.Message)
        ShowMessageDialog(ErrMsg)
    }
}

HandleOverlapConfirmation(IsConfirmed, ContextMap) {
    global g_IsPatching
    if (IsConfirmed) {
        ApplyPatchBranch(ContextMap["branch"], ContextMap["actions"], ContextMap["branchId"], ContextMap["isUpdate"])
    }
}

GetLanguageDisplayName(Code) {
    if (Code == "en-US") {
        return "English"
    } else if (Code == "ja-JP") {
        return "日本语"
    } else if (Code == "zh-TW") {
        return "繁體中文"
    } else {
        return ""
    }
}

; ==============================================================================
; 打补丁主流程：全量缓存命中 / 目标已就绪 / 增量命中任一成立即零网络完成；
; 全部未命中才经 EnsureMirrorReady() 惰性测速后下载兜底。
; offline.flag 不参与本流程（仅约束冷启动 manifest 云同步）。
; ==============================================================================
ApplyPatchBranch(PatchBranch, ActionsArray, BranchId, IsUpdate := false) {
    global g_ConfigCache, g_CurrentServer, g_InstallPath, g_IsPatching, g_PatchesCacheDir, g_ProjectName, MainStatusBar
    DeltaTempFiles := []
    try {
        ServerId := g_CurrentServer.Has("id") ? g_CurrentServer["id"] : "default"
        NormalizedInstallPath := PathUtil.Normalize(g_InstallPath)
        ProfileKey := GetProfileKey(ServerId, NormalizedInstallPath, BranchId)
        BackupRootDir := GetBackupRootDir(ServerId, NormalizedInstallPath, BranchId)
        BackupTextFile := A_ScriptDir . "\rawBackup\" . g_ProjectName . " 备份文件夹.txt"
        LocalCacheRootDir := PathUtil.Normalize(A_ScriptDir . "\" . g_PatchesCacheDir)
        if !DirExist(LocalCacheRootDir) {
            DirCreate(LocalCacheRootDir)
        }
        TempDownloadList := Map()
        SetStatusBarText()
        MainStatusBar.SetText("`t正在检查本地缓存的文件 MD5…")
        AllLocalCacheValid := true
        loop ActionsArray.Length {
            Act := ActionsArray[A_Index]
            ActType := SafeGet(Act, "type", "add")
            if ((ActType != "add" && ActType != "replace" && ActType != "run") || (Act["file_md5"] == "d41d8cd98f00b204e9800998ecf8427e")) {
                continue
            }
            LocalCacheFile := GetLocalCachePath(Act)
            KeyName := Act["remote_file_name"]
            if (FileExist(LocalCacheFile) && Act["file_md5"] != "" && HashFileMd5(LocalCacheFile) == Act["file_md5"]) {
                TempDownloadList[KeyName] := Map("src", LocalCacheFile, "fileAction", Act)
            } else {
                AllLocalCacheValid := false
            }
        }
        ; ── 网络决策后移：此处不再强制 SelectFastestMirrorNode() ──
        if (AllLocalCacheValid) {
            SetStatusBarText("本地缓存全部校验通过，已跳过网络下载。")
        }
        loop ActionsArray.Length {
            Act := ActionsArray[A_Index]
            ActType := SafeGet(Act, "type", "add")
            if ((ActType != "add" && ActType != "replace" && ActType != "run") || (Act["file_md5"] == "d41d8cd98f00b204e9800998ecf8427e")) {
                continue
            }
            KeyName := Act["remote_file_name"]
            if TempDownloadList.Has(KeyName) {
                continue
            }
            ; ── ① 目标文件已是目标版本（add/replace 通用）：零下载零写盘，直接视为就绪 ──
            TargetPath := ResolveTargetPath(SafeGet(Act, "target_relative_path", ""))
            if ((ActType == "add" || ActType == "replace") && Act["file_md5"] != "" && GetLocalTargetMd5Cached(TargetPath) == Act["file_md5"]) {
                SetStatusBarText("文件 [" . Act["file_name"] . "] 已是目标版本，跳过下载与应用。")
                ; [B6] 文件已是目标版本但可能被手动解除只读，按配置补设只读属性
                if (SafeBool(SafeGet(Act, "readonly", false))) {
                    SetFileReadOnly(TargetPath, true)
                }
                continue
            }
            ; ── ② 增量优先：replace 动作尝试基线匹配的增量包，失败静默回退全量 ──
            if (ActType == "replace" && TryApplyDeltaForAction(Act, KeyName, TempDownloadList, DeltaTempFiles)) {
                SetStatusBarText("文件 [" . Act["file_name"] . "] 已通过增量补丁应用完成。")
                continue
            }
            ; ── ③ 全量下载兜底：走到这里才确认需要网络（惰性测速，会话内复用）──
            EnsureMirrorReady()
            RemoteFileUrl := Act["remote_file_name"]
            LocalCacheFile := GetLocalCachePath(Act)
            SplitPath(LocalCacheFile, &SafeFilename, , &SafeExt)
            RandomSuffix := A_TickCount . "_" . Random(1000, 9999)
            TmpFile := PathUtil.Normalize(A_Temp . "\" . SafeFilename . "_" . RandomSuffix . ".tmp")
            if FileExist(TmpFile) {
                FileDelete(TmpFile)
            }
            if (!DownloadPatchFileAsync(RemoteFileUrl, TmpFile, Act)) {
                if FileExist(TmpFile) {
                    FileDelete(TmpFile)
                }
                throw Error("汉化补丁文件 [" . Act["file_name"] . "] 下载失败。")
            }
            if (Act["file_md5"] != "" && HashFileMd5(TmpFile) != Act["file_md5"]) {
                if FileExist(TmpFile) {
                    FileDelete(TmpFile)
                }
                throw Error("文件 [" . Act["file_name"] . "] MD5 不匹配，汉化补丁文件下载失败。")
            }
            if FileExist(LocalCacheFile) {
                FileDelete(LocalCacheFile)
            }
            FileMove(TmpFile, LocalCacheFile, 1)
            SetStatusBarText("文件 [" . Act["file_name"] . "] 下载并校验完成。")
            TempDownloadList[KeyName] := Map("src", LocalCacheFile, "fileAction", Act)
        }
        if !DirExist(BackupRootDir) {
            DirCreate(BackupRootDir)
        }
        TipText := "AION2 Chs Patch 备份文件夹，删除之前先撤销汉化。`r`n`r`n如果语言文件丢失导致错乱，在 PURPLE · Steam 修复文件。" . "`r`nPURPLE : AION2 - 游戏设置 - 检查文件；" . "`r`nSteam : AION2 - 属性 - 已安装的文件 - 验证游戏文件的完整性；"
        if !FileExist(BackupTextFile) {
            FileAppend(TipText, BackupTextFile, "UTF-8-RAW")
        }
        ManifestMap := Map("server_id", ServerId, "branch_id", BranchId, "install_path", NormalizedInstallPath, "patch_version", PatchBranch["latest_patch_version"], "actions", ActionsArray)
        WriteFileAtomic(BackupRootDir . "\backup_manifest.json", JSON.stringify(ManifestMap))
        loop ActionsArray.Length {
            Act := ActionsArray[A_Index]
            RelPath := Act["target_relative_path"]
            if InStr(RelPath, "..") {
                throw Error("非法配置：路径包含非法相对级别跳转 [" . RelPath . "]")
            }
            FinalPath := ResolveTargetPath(RelPath)
            BackupPath := PathUtil.Normalize(BackupRootDir . "\" . RelPath)
            SplitPath(FinalPath, , &FDir)
            SplitPath(BackupPath, , &BDir)
            if (Act["type"] == "remove") {
                if FileExist(FinalPath) {
                    ; [B3] 目标可能被旧版补丁设置为只读（更新版本时删旧文件），强制删除；失败中断
                    if (!ForceDeleteFile(FinalPath)) {
                        throw Error("无法删除文件 [" . Act["file_name"] . "]，请关闭游戏后重试。")
                    }
                }
            } else if (Act["type"] == "delete") {
                if FileExist(FinalPath) {
                    if (BDir != "" && !DirExist(BDir)) {
                        DirCreate(BDir)
                    }
                    if !FileExist(BackupPath) {
                        FileCopy(FinalPath, BackupPath, 1)
                        ; [B4] FileCopy 保留只读属性，备份副本必须清除，避免撤销时删除备份失败
                        ClearFileReadOnly(BackupPath)
                    }
                    ; [B4] 目标可能只读，强制删除；失败中断
                    if (!ForceDeleteFile(FinalPath)) {
                        throw Error("无法删除文件 [" . Act["file_name"] . "]，请关闭游戏后重试。")
                    }
                }
            } else if (Act["type"] == "add" || Act["type"] == "replace" || Act["type"] == "run") {
                if (Act["file_md5"] == "d41d8cd98f00b204e9800998ecf8427e") {
                    if (FDir != "" && !DirExist(FDir)) {
                        DirCreate(FDir)
                    }
                    if (Act["type"] == "replace" && FileExist(FinalPath)) {
                        if (BDir != "" && !DirExist(BDir)) {
                            DirCreate(BDir)
                        }
                        if !FileExist(BackupPath) {
                            FileCopy(FinalPath, BackupPath, 1)
                            ; [B5] 备份副本清除只读，防止传染备份目录
                            ClearFileReadOnly(BackupPath)
                        }
                    }
                    ; [F1] WriteFileAtomic 内部已对只读目标做防御
                    WriteFileAtomic(FinalPath, "")
                    ; [B5] 空文件占位同样按配置设置只读
                    if (SafeBool(SafeGet(Act, "readonly", false))) {
                        SetFileReadOnly(FinalPath, true)
                    }
                } else {
                    KeyName := Act["remote_file_name"]
                    if TempDownloadList.Has(KeyName) {
                        if (FDir != "" && !DirExist(FDir)) {
                            DirCreate(FDir)
                        }
                        if (Act["type"] == "replace" && FileExist(FinalPath)) {
                            if (BDir != "" && !DirExist(BDir)) {
                                DirCreate(BDir)
                            }
                            if !FileExist(BackupPath) {
                                FileCopy(FinalPath, BackupPath, 1)
                                ; [B4] 备份副本清除只读（原文件可能只读，防传染备份目录）
                                ClearFileReadOnly(BackupPath)
                            }
                        }
                        ; [B1] 覆盖前清除目标只读（重复汉化覆盖只读旧补丁文件，如 HotfixForNextBoot.ini）
                        if (FileExist(FinalPath)) {
                            ClearFileReadOnly(FinalPath)
                        }
                        FileCopy(TempDownloadList[KeyName]["src"], FinalPath, 1)
                        ; [B2] 按配置设置只读属性（核心新功能；增量路径产物也经此统一落盘）
                        if (SafeBool(SafeGet(Act, "readonly", false))) {
                            SetFileReadOnly(FinalPath, true)
                        }
                    }
                }
            }
        }
        CleanupDeltaTempFiles(DeltaTempFiles)
        LaunchRunActions(ActionsArray)
        g_ConfigCache.%ProfileKey% := {
            ServerID: ServerId,
            BranchID: BranchId,
            InstallPath: NormalizedInstallPath,
            IsPatched: 1,
            LocalPatchVersion: PatchBranch["latest_patch_version"],
            LocalPatchBranchID: BranchId
        }
        SaveAllConfig()
        SetStatusBarText()
        LangName := GetLanguageDisplayName(PatchBranch.Has("target_language") ? PatchBranch["target_language"] : "")
        if (LangName == "") {
            LangName := ServerId == 102 ? "繁體中文" : "日本语"
        }
        TempText := " ** " . LangName . " ** 。"
        SuccMsg := IsUpdate ? "汉化补丁已更新至最新版本。`r`n`r`n更新完成" . "，游戏内语言选择 " . TempText : "汉化补丁文件已成功释放至游戏目录。`r`n`r`n汉化完成" . "，游戏内语言选择 " . TempText
        ShowMessageDialog(SuccMsg)
    } catch Error as Err {
        CleanupDeltaTempFiles(DeltaTempFiles)
        SetStatusBarText()
        FailMsg := IsUpdate ? ("更新汉化补丁操作执行失败：`r`n`r`n" . Err.Message . "`r`n`r`n建议在 Steam - 验证游戏文件的完整性 / PURPLE - 检查文件。") : ("汉化操作执行失败：`r`n`r`n" . Err.Message . "`r`n`r`n建议在 Steam - 验证游戏文件的完整性 / PURPLE - 检查文件。")
        ShowMessageDialog(FailMsg)
    }
}

DoUpdatePatch(*) {
    global g_CurrentServer, g_InstallPath, g_IsPatching
    g_IsPatching := true
    RefreshUi()
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        ShowMessageDialog("确认 AION2 游戏安装目录。")
        return
    }
    UpdateBranches := GetPatchUpdates(g_CurrentServer)
    if (UpdateBranches.Length == 0) {
        ShowMessageDialog("当前无需要更新的汉化补丁。")
        return
    }
    ShowMultiBranchDialog(UpdateBranches, HandleUpdateBranchSelected, true)
}

HandleUpdateBranchSelected(SelectedBranch) {
    if (!SelectedBranch) {
        return
    }
    ExecuteChinesePatch(SelectedBranch, true)
}

DoRestorePatch(*) {
    global g_IsPatching
    g_IsPatching := true
    RefreshUi()
    try {
        DoRestorePatchInternal(false)
    } catch Error as Err {
        SetStatusBarText()
        ShowMessageDialog(Err.Message)
    }
}

DoRestorePatchInternal(IsSilent := false) {
    global g_ConfigCache, g_CurrentServer, g_InstallPath, g_IsPatching
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        throw Error("确认 AION2 游戏安装目录。")
    }
    KillProcessByFullPath()
    ServerId := g_CurrentServer.Has("id") ? g_CurrentServer["id"] : "default"
    NormalizedInstallPath := PathUtil.Normalize(g_InstallPath)
    LocalManifestPath := ""
    BackupRootDir := ""
    ProfileKey := ""
    SavedBranchID := 1
    BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
    if DirExist(BackupBaseDir) {
        loop files, BackupBaseDir . "\*", "D" {
            FolderName := A_LoopFileName
            if (SubStr(FolderName, 1, 8) == "Profile_") {
                TestManifestPath := A_LoopFileFullPath . "\backup_manifest.json"
                if FileExist(TestManifestPath) {
                    try {
                        ParsedTmp := JSON.parse(FileRead(TestManifestPath, "UTF-8"))
                        if (Type(ParsedTmp) == "Map" && ParsedTmp.Has("install_path")) {
                            if (StrLower(PathUtil.Normalize(ParsedTmp["install_path"])) == StrLower(NormalizedInstallPath)) {
                                ProfileKey := FolderName
                                BackupRootDir := PathUtil.Normalize(A_LoopFileFullPath)
                                LocalManifestPath := TestManifestPath
                                if (ParsedTmp.Has("branch_id")) {
                                    SavedBranchID := SafeNumber(ParsedTmp["branch_id"], 1)
                                }
                                if (ParsedTmp.Has("server_id")) {
                                    ServerId := ParsedTmp["server_id"]
                                }
                                break
                            }
                        }
                    }
                }
            }
        }
    }
    if (LocalManifestPath == "") {
        SavedBranchID := GetSavedBranchID()
        ProfileKey := GetProfileKey(ServerId, NormalizedInstallPath, SavedBranchID)
        BackupRootDir := GetBackupRootDir(ServerId, NormalizedInstallPath, SavedBranchID)
        LocalManifestPath := BackupRootDir . "\backup_manifest.json"
    }
    ActionsArray := []
    PatchBranch := ""
    if FileExist(LocalManifestPath) {
        try {
            Parsed := JSON.parse(FileRead(LocalManifestPath, "UTF-8"))
            if (Type(Parsed) == "Map" && Parsed.Has("actions") && Type(Parsed["actions"]) == "Array") {
                ActionsArray := Parsed["actions"]
            }
        }
    }
    if (ActionsArray.Length == 0) {
        Branches := g_CurrentServer["patch_branches"]
        if (Branches.Length == 0) {
            throw Error("当前服务器未发现可用的撤销配置。")
        }
        for Branch in Branches {
            if (Branch["id"] == SavedBranchID) {
                PatchBranch := Branch
                break
            }
        }
        if (!PatchBranch && Branches.Length > 0) {
            PatchBranch := Branches[1]
        }
        if (PatchBranch && PatchBranch.Has("actions")) {
            ActionsArray := PatchBranch["actions"]
        }
    }
    if (ActionsArray.Length == 0) {
        throw Error("当前汉化补丁配置异常，缺少撤销执行动作及备份清单。")
    }
    HasAnyPatchFile := false
    loop ActionsArray.Length {
        Act := ActionsArray[A_Index]
        RelPath := SafeGet(Act, "target_relative_path", "")
        if InStr(RelPath, "..") {
            continue
        }
        ActType := Act.Has("type") ? Act["type"] : "add"
        TargetPath := ResolveTargetPath(RelPath)
        BackupPath := PathUtil.Normalize(BackupRootDir . "\" . RelPath)
        if (ActType == "add" || ActType == "run") {
            if FileExist(TargetPath) {
                HasAnyPatchFile := true
                break
            }
        } else if (ActType == "replace" || ActType == "delete") {
            if FileExist(BackupPath) {
                HasAnyPatchFile := true
                break
            }
        }
    }
    Info := GetLocalPatchInfo()
    ; 补丁失效守卫：统一失效处理已完成进程/备份/状态清理与用户提示。
    ; 静默路径（更新补丁前置撤销）直接返回后，ExecuteChinesePatch 继续 ApplyPatchBranch 全新安装。
    if (Info["isInvalidated"]) {
        if (!IsSilent) {
            g_IsPatching := false
            SetStatusBarText("汉化补丁已失效，本地状态已清理，请使用工具“修复环境”功能或 Steam - 验证游戏文件的完整性 / PURPLE - 检查文件。")
            RefreshUi()
        }
        return
    }
    IsPatched := Info["isPatched"]
    if (IsPatched == 0 && !HasAnyPatchFile && !DirExist(BackupRootDir)) {
        if (!IsSilent) {
            throw Error("当前游戏未应用汉化，无需执行撤销操作。")
        }
        return
    }
    if (IsPatched == 1 && !HasAnyPatchFile && !DirExist(BackupRootDir)) {
        if (ProfileKey != "" && g_ConfigCache.HasOwnProp(ProfileKey)) {
            g_ConfigCache.%ProfileKey%.IsPatched := 0
            g_ConfigCache.%ProfileKey%.LocalPatchVersion := ""
            g_ConfigCache.%ProfileKey%.LocalPatchBranchID := 0
            SaveAllConfig()
        }
        if (!IsSilent) {
            throw Error("未检测到汉化补丁文件，已重置配置状态。")
        }
        return
    }
    FailedFiles := []
    loop ActionsArray.Length {
        Act := ActionsArray[A_Index]
        RelPath := SafeGet(Act, "target_relative_path", "")
        if InStr(RelPath, "..") {
            continue
        }
        ActType := Act.Has("type") ? Act["type"] : "add"
        if (ActType == "run") {
            FinalPath := ResolveTargetPath(RelPath)
            if FileExist(FinalPath) {
                ; [C1] 补丁依赖文件可能被设为只读，强制删除
                if (!ForceDeleteFile(FinalPath)) {
                    FailedFiles.Push(RelPath)
                }
            }
        }
    }
    loop ActionsArray.Length {
        Act := ActionsArray[A_Index]
        RelPath := SafeGet(Act, "target_relative_path", "")
        if InStr(RelPath, "..") {
            continue
        }
        ActType := Act.Has("type") ? Act["type"] : "add"
        if (ActType == "run") {
            continue
        }
        FinalPath := ResolveTargetPath(RelPath)
        BackupPath := PathUtil.Normalize(BackupRootDir . "\" . RelPath)
        SplitPath(FinalPath, , &FDir)
        if (ActType == "add") {
            if FileExist(FinalPath) {
                ; [C1] 补丁释放的文件可能被设为只读（如 HotfixForNextBoot.ini），强制删除
                if (!ForceDeleteFile(FinalPath)) {
                    FailedFiles.Push(RelPath)
                }
            }
        } else if (ActType == "replace" || ActType == "delete") {
            if (!FileExist(BackupPath)) {
                continue
            }
            if (FDir != "" && !DirExist(FDir)) {
                try {
                    DirCreate(FDir)
                } catch {
                    FailedFiles.Push(RelPath)
                    continue
                }
            }
            try {
                ; [C2] 目标位置若残留只读文件（补丁曾对 replace 目标设只读），覆盖前必须清除
                if (FileExist(FinalPath)) {
                    ClearFileReadOnly(FinalPath)
                }
                FileCopy(BackupPath, FinalPath, 1)
                ; [C2] 备份文件可能携带只读属性（历史遗留），删除前防御性清除
                ClearFileReadOnly(BackupPath)
                FileDelete(BackupPath)
            } catch {
                FailedFiles.Push(RelPath)
            }
        }
    }
    if (ProfileKey != "") {
        if (!g_ConfigCache.HasOwnProp(ProfileKey)) {
            g_ConfigCache.%ProfileKey% := {}
        }
        g_ConfigCache.%ProfileKey%.IsPatched := 0
        g_ConfigCache.%ProfileKey%.LocalPatchVersion := ""
        g_ConfigCache.%ProfileKey%.LocalPatchBranchID := 0
        SaveAllConfig()
    }
    if (FailedFiles.Length == 0 && DirExist(BackupRootDir)) {
        ; [E1] 递归清除只读后删除备份目录，防止只读残留导致 DirDelete 失败、目录静默残留
        ForceDeleteDirectory(BackupRootDir)
    }
    if (FailedFiles.Length > 0) {
        FailMessage := "部分备份文件还原失败，建议在 Steam - 验证游戏文件的完整性 / PURPLE - 检查文件。"
        if (!IsSilent) {
            ShowMessageDialog(FailMessage)
        } else {
            throw Error(FailMessage)
        }
        return
    }
    if (!IsSilent) {
        ShowMessageDialog("已清除汉化补丁，恢复游戏默认语言。`r`n`r`n撤销完成。")
    }
}

OnPicRefreshStatusClick(*) {
    global g_IsRefreshing
    if (g_IsSyncing || g_IsPatching || g_IsRefreshing) {
        return
    }
    g_IsRefreshing := true
    RefreshUi()
    try {
        Info := GetLocalPatchInfo()
        launchedCount := 0
        if (Info["isPatched"] == 1 && Info["profileKey"] != "") {
            BackupRootDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup\" . Info["profileKey"])
            ManifestPath := BackupRootDir . "\backup_manifest.json"
            if FileExist(ManifestPath) {
                try {
                    Parsed := JSON.parse(FileRead(ManifestPath, "UTF-8"))
                    if (Type(Parsed) == "Map" && Parsed.Has("actions")) {
                        launchedCount := LaunchRunActions(Parsed["actions"])
                    }
                }
            }
        }
        RefreshUi()
        if (Info["isInvalidated"]) {
            SetStatusBarText("检测到汉化文件失效，已重置按钮状态。")
        } else if (Info["isPatched"] == 1) {
            if (launchedCount > 0) {
                SetStatusBarText("汉化补丁状态正常，已自动唤醒 " . launchedCount . " 个依赖程序。")
            } else {
                SetStatusBarText("汉化补丁状态正常。")
            }
        } else {
            SetStatusBarText("当前未安装汉化补丁或已重置。")
        }
    } finally {
        SetTimer(EndRefreshLock, -150)
    }
    EndRefreshLock() {
        g_IsRefreshing := false
        RefreshUi()
    }
}

OnDiagButtonClick(*) {
    global g_CurrentServer, g_InstallPath, g_IsPatching, g_IsRefreshing, g_IsSyncing, g_ProjectName
    static LastClickTime := 0
    if (g_IsSyncing || g_IsPatching || g_IsRefreshing) {
        return
    }
    if (A_TickCount - LastClickTime < 2000) {
        return
    }
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        SetStatusBarText("确认 AION2 游戏安装目录。")
        return
    }
    LastClickTime := A_TickCount
    SetStatusBarText("正在生成诊断报告…")
    DiagReportList := GetPatchDiagnosticData()
    if (DiagReportList.Length == 0) {
        SetStatusBarText("未找到有效的诊断数据。")
        return
    }
    ServerName := (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("name")) ? g_CurrentServer["name"] : "未知服务器"
    PatchFiles := []
    BackupFiles := []
    OtherFiles := []
    for Item in DiagReportList {
        Category := SafeGet(Item, "category", "")
        if (Category == "BackupDir") {
            BackupFiles.Push(Item)
        } else if (Category == "OtherFiles") {
            OtherFiles.Push(Item)
        } else {
            PatchFiles.Push(Item)
        }
    }
    TextReport := Format("==== {} 诊断报告 ====`r`n", g_ProjectName) . Format("当前服务器: {}`r`n", ServerName) . Format("游戏安装目录: {}`r`n", g_InstallPath) . Format("检测文件总数: {} 项 (安装目录: {} 项, 备份目录: {} 项, 其他文件: {} 项)`r`n", DiagReportList.Length, PatchFiles.Length, BackupFiles.Length, OtherFiles.Length) . "==================================================`r`n`r`n"
    TextReport .= "一、 游戏安装目录信息`r`n"
    TextReport .= "--------------------------------------------------`r`n"
    if (PatchFiles.Length > 0) {
        for Index, Item in PatchFiles {
            TextReport .= Format("[{}] 相对路径: {}`r`n", Index, Item["relative_path"]) . Format(" 绝对路径: {}`r`n", Item["full_path"])
            if (Item["file_exists"]) {
                ; [G5-展示] 补充只读状态（HotfixForNextBoot.ini 等只读补丁文件在此段展示）
                TextReport .= Format(" 文件状态: 存在 | 大小: {} ({} 字节) | 只读: {}`r`n", Item["file_size_formatted"], Item["file_size"], (Item.Has("file_readonly") ? (Item["file_readonly"] ? "是" : "否") : "未知")) . Format(" 实际 MD5: {}`r`n", Item["file_md5"])
            } else {
                TextReport .= " 文件状态: 不存在`r`n"
            }
            TextReport .= "--------------------------------------------------`r`n"
        }
    } else {
        TextReport .= "未检测到补丁文件。`r`n--------------------------------------------------`r`n"
    }
    TextReport .= "`r`n"
    TextReport .= "二、 本地备份目录信息`r`n"
    TextReport .= "--------------------------------------------------`r`n"
    if (BackupFiles.Length > 0) {
        for Index, Item in BackupFiles {
            TextReport .= Format("[{}] 相对路径: {}`r`n", Index, Item["relative_path"]) . Format(" 绝对路径: {}`r`n", Item["full_path"])
            if (Item["file_exists"]) {
                TextReport .= Format(" 文件状态: 存在 | 大小: {} ({} 字节) | 只读: {}`r`n", Item["file_size_formatted"], Item["file_size"], (Item.Has("file_readonly") ? (Item["file_readonly"] ? "是" : "否") : "未知")) . Format(" 实际 MD5: {}`r`n", Item["file_md5"])
            } else {
                TextReport .= " 文件状态: 不存在`r`n"
            }
            TextReport .= "--------------------------------------------------`r`n"
        }
    } else {
        TextReport .= "未检测到备份文件。`r`n--------------------------------------------------`r`n"
    }
    TextReport .= "`r`n"
    TextReport .= "三、 其他关键文件信息`r`n"
    TextReport .= "--------------------------------------------------`r`n"
    if (OtherFiles.Length > 0) {
        for Index, Item in OtherFiles {
            TextReport .= Format("[{}] 绝对路径: {}`r`n", Index, Item["full_path"])
            if (Item["file_exists"]) {
                ; [G5-展示] 补充只读状态（与安装目录/备份段保持一致）
                TextReport .= Format(" 文件状态: 存在 | 大小: {} ({} 字节) | 只读: {}`r`n", Item["file_size_formatted"], Item["file_size"], (Item.Has("file_readonly") ? (Item["file_readonly"] ? "是" : "否") : "未知")) . Format(" 实际 MD5: {}`r`n", Item["file_md5"])
            } else {
                TextReport .= " 文件状态: 不存在`r`n"
            }
            TextReport .= "--------------------------------------------------`r`n"
        }
    } else {
        TextReport .= "未检测到其他指定文件。`r`n--------------------------------------------------`r`n"
    }
    A_Clipboard := TextReport
    SetStatusBarText("诊断报告已成功复制到剪贴板。")
}

OnBtnRepairClick(*) {
    global g_CurrentServer, g_InstallPath, g_IsPatching, g_IsSyncing
    if (g_IsSyncing || g_IsPatching) {
        return
    }
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        ShowMessageDialog("请先确认 AION2 游戏安装目录。")
        return
    }
    HasValidRepair := false
    if (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("repair_config")) {
        RCList := g_CurrentServer["repair_config"]
        if (Type(RCList) == "Array") {
            for RCItem in RCList {
                if (Type(RCItem) == "Map" && RCItem.Has("actions") && Type(RCItem["actions"]) == "Array" && RCItem["actions"].Length > 0) {
                    HasValidRepair := true
                    break
                }
            }
        }
    }
    if (!HasValidRepair) {
        ShowMessageDialog("当前服务器暂未配置修复选项。")
        return
    }
    g_IsPatching := true
    RefreshUi()
    ShowConfirmDialog("是否确认执行本地语言环境修复？`r`n`r`n将清理已知汉化文件，并恢复至游戏默认语言。", HandleConfirmResult)
    HandleConfirmResult(IsConfirmed) {
        if (IsConfirmed) {
            ExecuteRepairConfig(g_CurrentServer)
        }
    }
}

; ==============================================================================
; 5. 进程控制与程序运行模块
; ==============================================================================
LaunchPlatformUrl(UrlKey, PlatformName) {
    global g_CurrentServer, g_IsPatching, g_IsSyncing
    static LastClickTime := 0
    if (g_IsSyncing || g_IsPatching) {
        return
    }
    if (A_TickCount - LastClickTime < 2000) {
        return
    }
    if (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has(UrlKey) && g_CurrentServer[UrlKey] != "") {
        TargetUrl := g_CurrentServer[UrlKey]
        LastClickTime := A_TickCount
        try {
            if (PlatformName == "Steam") {
                SteamExePath := GetSteamExePath()
                if (SteamExePath != "" && FileExist(SteamExePath)) {
                    Run(TargetUrl)
                } else {
                    SetStatusBarText("未找到已安装的 Steam 客户端。")
                }
            } else if (PlatformName == "PURPLE") {
                PurpleExePath := GetPurpleExePath()
                if (PurpleExePath != "" && FileExist(PurpleExePath)) {
                    Run('"' . PurpleExePath . '" ' . TargetUrl)
                } else {
                    SetStatusBarText("未找到已安装的 PURPLE 客户端。")
                }
            }
        } catch Error as Err {
            ShowMessageDialog("启动 " . PlatformName . " 失败：`r`n" . Err.Message)
        }
    } else {
        SetStatusBarText("当前服务器不在 " . PlatformName . " 运营。")
    }
}

GetSteamExePath() {
    SteamCommandRoot := "HKEY_CLASSES_ROOT\steam\Shell\Open\Command"
    TryExtractExeFromCommand(CmdStr) {
        if (CmdStr == "") {
            return ""
        }
        NumArgs := 0
        pArgv := DllCall("shell32\CommandLineToArgvW", "Str", CmdStr, "Int*", &NumArgs, "Ptr")
        if (!pArgv) {
            return ""
        }
        try {
            ExePath := StrGet(NumGet(pArgv, 0, "Ptr"), "UTF-16")
            if (ExePath != "" && FileExist(ExePath)) {
                return ExePath
            }
        } finally {
            DllCall("kernel32\LocalFree", "Ptr", pArgv)
        }
        return ""
    }
    if (ExeFound := TryExtractExeFromCommand(SafeRegRead(SteamCommandRoot))) {
        return ExeFound
    }
    return ""
}

GetPurpleExePath() {
    SystemPlayNcRoot := "HKEY_LOCAL_MACHINE\SOFTWARE\plaync\Purple"
    UserPlayNcRoot := "HKEY_CURRENT_USER\SOFTWARE\plaync\Purple"
    TryCheckPurpleExe(RawBaseDir) {
        if (RawBaseDir == "") {
            return ""
        }
        CleanPath := PathUtil.Normalize(RawBaseDir)
        ExePath := CleanPath . "\PurpleLauncher.exe"
        if FileExist(ExePath) {
            return ExePath
        }
        return ""
    }
    SetRegView 64
    if (ExeFound := TryCheckPurpleExe(SafeRegRead(SystemPlayNcRoot, "BaseDir"))) {
        SetRegView "Default"
        return ExeFound
    }
    SetRegView 32
    if (ExeFound := TryCheckPurpleExe(SafeRegRead(SystemPlayNcRoot, "BaseDir"))) {
        SetRegView "Default"
        return ExeFound
    }
    SetRegView "Default"
    if (ExeFound := TryCheckPurpleExe(SafeRegRead(UserPlayNcRoot, "BaseDir"))) {
        return ExeFound
    }
    return ""
}

IsGameProcessRunning() {
    global g_DefaultGameProcesses, g_GlobalConfigData
    ProcessList := g_DefaultGameProcesses
    if (Type(g_GlobalConfigData) == "Map" && g_GlobalConfigData.Has("game_processes")) {
        ConfigList := g_GlobalConfigData["game_processes"]
        if (Type(ConfigList) == "Array" && ConfigList.Length > 0) {
            ProcessList := ConfigList
        }
    }
    for ProcName in ProcessList {
        StrProc := SafeString(ProcName)
        if (StrProc != "" && ProcessExist(StrProc)) {
            return true
        }
    }
    return false
}

ResolveTargetPath(RelPath) {
    global g_InstallPath
    CleanPath := StrReplace(RelPath, "/", "\")
    CleanPath := LTrim(CleanPath, "\")
    LocalAppDataDir := EnvGet("LOCALAPPDATA")
    if (LocalAppDataDir == "") {
        RoamingPos := InStr(A_AppData, "\", false, -1)
        LocalAppDataDir := (RoamingPos > 0) ? SubStr(A_AppData, 1, RoamingPos) . "Local" : A_AppData
    }
    CleanPath := StrReplace(CleanPath, "{AppDir}", A_ScriptDir, false)
    CleanPath := StrReplace(CleanPath, "{Temp}", A_Temp, false)
    CleanPath := StrReplace(CleanPath, "{AppData}", A_AppData, false)
    CleanPath := StrReplace(CleanPath, "{LocalAppData}", LocalAppDataDir, false)
    ; %VAR% 交给 PathUtil.Normalize 内部 _ExpandEnvironmentVariables 处理
    if InStr(CleanPath, ":") {
        return PathUtil.Normalize(CleanPath)
    }
    return PathUtil.Normalize(g_InstallPath . "\" . CleanPath)
}

RunTargetProgram(FullPath, IsHide := false) {
    if !FileExist(FullPath) {
        return
    }
    SplitPath(FullPath, , &WorkDir)
    RunOptions := IsHide ? "Hide" : ""
    try {
        Run(FullPath, WorkDir, RunOptions)
    }
}

LaunchRunActions(ActionsArray) {
    launched := 0
    if (Type(ActionsArray) != "Array") {
        return launched
    }
    for Act in ActionsArray {
        if (Type(Act) != "Map") {
            continue
        }
        ActType := SafeGet(Act, "type", "add")
        if (ActType == "run") {
            RelPath := SafeGet(Act, "target_relative_path", "")
            if (RelPath == "" || InStr(RelPath, "..")) {
                continue
            }
            TargetPath := ResolveTargetPath(RelPath)
            if FileExist(TargetPath) {
                SplitPath(TargetPath, &ExeName)
                if (!ProcessExist(ExeName)) {
                    IsHide := Act.Has("hide") ? Act["hide"] : false
                    RunTargetProgram(TargetPath, IsHide)
                    launched++
                }
            }
        }
    }
    return launched
}

KillProcessByFullPath() {
    global g_CurrentServer, g_InstallPath
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        return
    }
    ServerId := g_CurrentServer.Has("id") ? g_CurrentServer["id"] : "default"
    NormalizedInstallPath := StrLower(PathUtil.Normalize(g_InstallPath))
    SavedBranchID := GetSavedBranchID()
    BackupRootDir := GetBackupRootDir(ServerId, NormalizedInstallPath, SavedBranchID)
    LocalManifestPath := BackupRootDir . "\backup_manifest.json"
    ActionsArray := []
    if FileExist(LocalManifestPath) {
        try {
            Parsed := JSON.parse(FileRead(LocalManifestPath, "UTF-8"))
            if (Type(Parsed) == "Map" && Parsed.Has("actions") && Type(Parsed["actions"]) == "Array") {
                ActionsArray := Parsed["actions"]
            }
        }
    }
    if (ActionsArray.Length == 0 && g_CurrentServer.Has("patch_branches")) {
        for Branch in g_CurrentServer["patch_branches"] {
            if (Branch.Has("actions") && Type(Branch["actions"]) == "Array") {
                for Act in Branch["actions"] {
                    ActionsArray.Push(Act)
                }
            }
        }
    }
    TargetRunFiles := Map()
    for Act in ActionsArray {
        ActType := SafeString(SafeGet(Act, "type", ""))
        RelPath := SafeString(SafeGet(Act, "target_relative_path", ""))
        if (ActType == "run" && RelPath != "") {
            ResolvedPath := ResolveTargetPath(RelPath)
            TargetRunFiles[StrLower(PathUtil.Normalize(ResolvedPath))] := true
        }
    }
    if (TargetRunFiles.Count == 0) {
        return
    }
    currentPid := DllCall("Kernel32.dll\GetCurrentProcessId", "UInt")
    killedByAPI := false
    try {
        hSnapshot := DllCall("Kernel32.dll\CreateToolhelp32Snapshot", "UInt", 0x02, "UInt", 0, "Ptr")
        if (hSnapshot != -1) {
            bufSize := (A_PtrSize = 8) ? 568 : 556
            PROCESSENTRY32 := Buffer(bufSize, 0)
            NumPut("UInt", bufSize, PROCESSENTRY32, 0)
            killedCount := 0
            if DllCall("Kernel32.dll\Process32First", "Ptr", hSnapshot, "Ptr", PROCESSENTRY32) {
                Loop {
                    procID := NumGet(PROCESSENTRY32, 8, "UInt")
                    if (procID != currentPid) {
                        try {
                            rawPath := ProcessGetPath(procID)
                            if (rawPath != "") {
                                procPath := StrLower(PathUtil.Normalize(rawPath))
                                if TargetRunFiles.Has(procPath) {
                                    try {
                                        ProcessClose(procID)
                                        killedCount++
                                    }
                                }
                            }
                        }
                    }
                } until !DllCall("Kernel32.dll\Process32Next", "Ptr", hSnapshot, "Ptr", PROCESSENTRY32)
            }
            DllCall("Kernel32.dll\CloseHandle", "Ptr", hSnapshot)
            if (killedCount > 0) {
                killedByAPI := true
            }
        }
    } catch {
        killedByAPI := false
    }
    if (!killedByAPI) {
        try {
            wmi := ComObjGet("winmgmts:\\.\root\cimv2")
            query := wmi.ExecQuery("SELECT ProcessId, ExecutablePath FROM Win32_Process WHERE ExecutablePath IS NOT NULL")
            for item in query {
                if (item.ExecutablePath != "" && item.ProcessId != currentPid) {
                    ProcPath := StrLower(PathUtil.Normalize(item.ExecutablePath))
                    if TargetRunFiles.Has(ProcPath) {
                        try {
                            ProcessClose(item.ProcessId)
                        }
                    }
                }
            }
            killedByAPI := true
        } catch {
            killedByAPI := false
        }
    }
    if (!killedByAPI) {
        try {
            targetExeNames := Map()
            for targetPath, _ in TargetRunFiles {
                SplitPath(targetPath, &exeName)
                if (exeName != "") {
                    targetExeNames[StrLower(exeName)] := true
                }
            }
            for exeName, _ in targetExeNames {
                while (pid := ProcessExist(exeName)) {
                    if (pid == currentPid) {
                        break
                    }
                    try {
                        ProcessClose(pid)
                    } catch {
                        break
                    }
                }
            }
        }
    }
}

; ==============================================================================
; 6. 网络测速、下载与更新检查模块
; ==============================================================================
SelectFastestMirrorNode() {
    global g_BestDownloadPrefix, g_BestLatency, g_CleanPreUrl, g_CleanProxyMirrors, g_PatchManifestFilename, MainStatusBar
    Candidates := [
        {
            Prefix: "",
            TestUrl: g_CleanPreUrl . "/" . g_PatchManifestFilename
        }
    ]
    for Mirror in g_CleanProxyMirrors {
        Candidates.Push({
            Prefix: Mirror,
            TestUrl: Mirror . "/" . g_CleanPreUrl . "/" . g_PatchManifestFilename
        })
    }
    SetStatusBarText()
    MainStatusBar.SetText("`t正在对代理进行网络测速…")
    ReqList := []
    for Candidate in Candidates {
        try {
            whr := WinHttpRequest()
            whr.whr.SetProxy(1)
            whr.Open("HEAD", Candidate.TestUrl, true)
            whr.SetRequestHeader("User-Agent", "Mozilla/5.0")
            ReqList.Push({
                req: whr,
                prefix: Candidate.Prefix,
                startTime: A_TickCount,
                finished: false,
                latency: 99999
            })
            whr.Send()
        } catch {
            continue
        }
    }
    g_BestLatency := 99999
    g_BestDownloadPrefix := ""
    MaxWaitMs := 3000
    StartWait := A_TickCount
    while (A_TickCount - StartWait < MaxWaitMs) {
        AllFinished := true
        for item in ReqList {
            if item.finished {
                continue
            }
            try {
                if item.req.WaitForResponse(0.01) {
                    item.finished := true
                    if (item.req.Status == 200 || item.req.Status == 301 || item.req.Status == 302) {
                        item.latency := A_TickCount - item.startTime
                        if (item.latency < g_BestLatency) {
                            g_BestLatency := item.latency
                            g_BestDownloadPrefix := item.prefix
                        }
                    }
                } else {
                    AllFinished := false
                }
            } catch {
                item.finished := true
            }
        }
        if (g_BestLatency < 500 || AllFinished) {
            break
        }
        Sleep(30)
    }
    if (g_BestLatency >= 99999) {
        throw Error("所有下载节点连接超时，检查网络或开启加速器。")
    }
    return g_BestDownloadPrefix
}

; ==============================================================================
; 网络动作统一收口（惰性测速）：仅当全量缓存/目标版本/增量全部未命中、
; 确认需要真实下载时调用。本次会话测速成功后置位复用；失败不置位，可重试。
; 注意：offline.flag 只约束冷启动的 manifest 云同步（StartCloudSync），
; 不参与打补丁/修复的下载兜底——缓存不命中就正常联网下载。
; ==============================================================================
EnsureMirrorReady() {
    global g_MirrorProbeDone
    if (g_MirrorProbeDone) {
        return
    }
    SelectFastestMirrorNode()
    g_MirrorProbeDone := true
}

; 统一下载 URL 解析：完整 URL 直连，相对路径走镜像代理
ResolveRemoteDownloadUrl(RemoteFileUrl) {
    global g_BestDownloadPrefix, g_CleanPreUrl
    CleanRemotePath := StrReplace(RemoteFileUrl, "\", "/")
    CleanRemotePath := RegExReplace(CleanRemotePath, "i)^https?://", "")
    CleanRemotePath := LTrim(CleanRemotePath, "/")
    if (InStr(RemoteFileUrl, "://")) {
        ; 完整 URL：剥离协议头后由镜像前缀 + 原始域名构成代理地址
        return (g_BestDownloadPrefix != "") ? g_BestDownloadPrefix . "/" . CleanRemotePath : RemoteFileUrl
    }
    return (g_BestDownloadPrefix != "") ? g_BestDownloadPrefix . "/" . g_CleanPreUrl . "/" . CleanRemotePath : g_CleanPreUrl . "/" . CleanRemotePath
}

DownloadPatchFileAsync(RemoteFileUrl, DestPath, FileAction) {
    global MainStatusBar, g_BestDownloadPrefix, g_BestLatency
    TargetUrl := ResolveRemoteDownloadUrl(RemoteFileUrl)
    NodeText := (g_BestDownloadPrefix != "") ? Format("节点: {}ms", g_BestLatency) : "直连"
    TotalBytes := SafeNumber(FileAction["file_size"], 0)
    ParentDir := ""
    SplitPath(DestPath, , &ParentDir)
    if (ParentDir != "" && !DirExist(ParentDir)) {
        try {
            DirCreate(ParentDir)
        }
    }
    if FileExist(DestPath) {
        try {
            FileDelete(DestPath)
        } catch {
            return false
        }
    }
    isDone := false
    hasError := false
    OnFinishedCallback(result) {
        if (result is OSError || result is Error) {
            hasError := true
        }
        isDone := true
    }
    OnProgressCallback(downloaded, total) {
        if (total > 0 && TotalBytes <= 0) {
            TotalBytes := total
        }
        CurrentSizeStr := FormatFileSize(downloaded)
        TotalStr := (TotalBytes > 0) ? FormatFileSize(TotalBytes) : "未知大小"
        StatusText := Format("`t正在下载补丁文件：{} [{} / {}] ({})", FileAction["file_name"], CurrentSizeStr, TotalStr, NodeText)
        SetStatusBarText()
        MainStatusBar.SetText(StatusText)
    }
    SetStatusBarText()
    MainStatusBar.SetText(Format("`t开始下载补丁文件：{} ({})", FileAction["file_name"], NodeText))
    try {
        req := DownloadAsync(TargetUrl, DestPath, OnFinishedCallback, OnProgressCallback)
    } catch {
        return false
    }
    MaxWaitMs := 600000
    StartWait := A_TickCount
    while (!isDone && A_TickCount - StartWait < MaxWaitMs) {
        Sleep(50)
    }
    if (!isDone) {
        hasError := true
    }
    if (hasError || !FileExist(DestPath) || FileGetSize(DestPath) == 0) {
        return false
    }
    return true
}

HttpGetText(ApiUrl, TimeoutSeconds := 5) {
    try {
        Whr := WinHttpRequest()
        whr.whr.SetProxy(1)
        Whr.Open("GET", ApiUrl, true)
        Whr.SetRequestHeader("User-Agent", "Mozilla/5.0")
        Whr.Send()
        if (Whr.WaitForResponse(TimeoutSeconds)) {
            if (Whr.Status == 200) {
                return Whr.ResponseText
            }
        }
    } catch {
        return ""
    }
    return ""
}

CheckClientUpdate(UpdateMap, OnComplete := "") {
    global g_CurrentAppVersion
    if (Type(UpdateMap) != "Map" || !UpdateMap.Has("latest_client_version")) {
        if (OnComplete) {
            OnComplete()
        }
        return
    }
    LatestVersion := SafeString(UpdateMap["latest_client_version"])
    MinRequiredVersion := UpdateMap.Has("min_required_version") ? SafeString(UpdateMap["min_required_version"]) : ""
    ChangelogText := UpdateMap.Has("changelog") ? SafeString(UpdateMap["changelog"]) : ""
    IsForceUpdate := (MinRequiredVersion != "" && VerCompare(MinRequiredVersion, g_CurrentAppVersion) > 0)
    HasNewVersion := (LatestVersion != "" && VerCompare(LatestVersion, g_CurrentAppVersion) > 0)
    if (IsForceUpdate || HasNewVersion) {
        DownloadUrlMain := UpdateMap.Has("client_download_url_main") ? SafeString(UpdateMap["client_download_url_main"]) : ""
        DownloadUrlMinor := UpdateMap.Has("client_download_url_minor") ? SafeString(UpdateMap["client_download_url_minor"]) : ""
        ShowAppUpdateDialog(ChangelogText, DownloadUrlMain, DownloadUrlMinor, IsForceUpdate, OnComplete)
    } else {
        if (OnComplete) {
            OnComplete()
        }
    }
}

CheckBulletin(BulletinMap, OnComplete := "") {
    global g_LastSeenBulletinVersion
    if (Type(BulletinMap) != "Map" || !BulletinMap.Has("latest_bulletin_version")) {
        if (OnComplete) {
            OnComplete()
        }
        return
    }
    LatestVersion := SafeString(BulletinMap["latest_bulletin_version"])
    BulletinText := BulletinMap.Has("changelog") ? SafeString(BulletinMap["changelog"]) : ""
    if (LatestVersion != "" && VerCompare(LatestVersion, g_LastSeenBulletinVersion) > 0 && BulletinText != "") {
        ShowBulletinDialog(BulletinText, LatestVersion, OnComplete)
    } else {
        if (OnComplete) {
            OnComplete()
        }
    }
}

; ==============================================================================
; 7. UI界面刷新与通用辅助工具模块
; ==============================================================================
RefreshUi() {
    global BtnBrowse, BtnChinese, PicRefreshStatus, BtnReset, BtnRestore, BtnRepair, BtnScan, BtnUpdate, ComboServerList, EditInstallPath, g_ConfigCache, g_CurrentServer, g_InstallPath, g_IsPatching, g_IsSyncing, g_IsRefreshing, g_WindowsOffset, MainGui, PicPurple, PicSteam, Picdiag, TabCtrl, TextTipInfo
    ShowGameRunningTip := (!g_IsSyncing && IsGameProcessRunning())
    HasSteamUrl := (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("steam_url") && g_CurrentServer["steam_url"] != "")
    HasPurpleUrl := (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("purple_url") && g_CurrentServer["purple_url"] != "")
    IsSyncEnabled := (!g_IsSyncing && !g_IsPatching)
    IsSteamEnabled := (!g_IsSyncing && !g_IsPatching && HasSteamUrl)
    IsPurpleEnabled := (!g_IsSyncing && !g_IsPatching && HasPurpleUrl)
    IsSDiagEnabled := (!g_IsSyncing && !g_IsPatching)
    IsRefreshEnabled := (!g_IsSyncing && !g_IsPatching && !g_IsRefreshing)
    SyncImg := IsSyncEnabled ? ".\AutoHotkey\sync.png" : ".\AutoHotkey\syncdis.png"
    SteamImg := IsSteamEnabled ? ".\AutoHotkey\steam.png" : ".\AutoHotkey\steamdis.png"
    PurpleImg := IsPurpleEnabled ? ".\AutoHotkey\purple.png" : ".\AutoHotkey\purpledis.png"
    DiagImg := IsSDiagEnabled ? ".\AutoHotkey\diag.png" : ".\AutoHotkey\diagdis.png"
    RefreshImg := IsRefreshEnabled ? ".\AutoHotkey\refresh.png" : ".\AutoHotkey\refreshdis.png"
    SetPicControlBitmap(PicSync, SyncImg)
    SetPicControlBitmap(PicSteam, SteamImg)
    SetPicControlBitmap(PicPurple, PurpleImg)
    SetPicControlBitmap(Picdiag, DiagImg)
    SetPicControlBitmap(PicRefreshStatus, RefreshImg)
    if (TabCtrl.Value != 1) {
        TextTipInfo.Opt("+Hidden")
        return
    }
    try {
        if (ShowGameRunningTip) {
            TextTipInfo.Opt("-Hidden")
            TabCtrl.Move(, , , 478)
            BtnUpdate.Move(, 443)
            BtnChinese.Move(, 443)
            BtnRestore.Move(, 443)
            BtnRepair.Move(, 443)
            PicSteam.Move(, 446)
            TextSplit.Move(, 450)
            PicPurple.Move(, 445)
            Picdiag.Move(, 445)
            PicRefreshStatus.Move(, 445)
            MainGui.Move(, , , 508 + g_WindowsOffset.h)
        } else {
            TextTipInfo.Opt("+Hidden")
            TabCtrl.Move(, , , 458)
            BtnUpdate.Move(, 423)
            BtnChinese.Move(, 423)
            BtnRestore.Move(, 423)
            BtnRepair.Move(, 423)
            PicSteam.Move(, 426)
            TextSplit.Move(, 430)
            PicPurple.Move(, 425)
            Picdiag.Move(, 425)
            PicRefreshStatus.Move(, 425)
            MainGui.Move(, , , 488 + g_WindowsOffset.h)
        }
    } finally {
        try {
            WinRedraw("ahk_id " MainGui.Hwnd)
        }
    }
    if (g_IsPatching || g_IsSyncing) {
        BtnUpdate.Opt("+Disabled")
        BtnChinese.Opt("+Disabled")
        BtnRestore.Opt("+Disabled")
        BtnRepair.Opt("+Disabled")
        BtnScan.Opt("+Disabled")
        BtnBrowse.Opt("+Disabled")
        BtnReset.Opt("+Disabled")
        ComboServerList.Opt("+Disabled")
        return
    }
    ComboServerList.Opt("-Disabled")
    BtnScan.Opt("-Disabled")
    BtnBrowse.Opt("-Disabled")
    HasValidRepair := false
    if (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("repair_config")) {
        RCList := g_CurrentServer["repair_config"]
        if (Type(RCList) == "Array") {
            for RCItem in RCList {
                if (Type(RCItem) == "Map" && RCItem.Has("actions") && Type(RCItem["actions"]) == "Array" && RCItem["actions"].Length > 0) {
                    HasValidRepair := true
                    break
                }
            }
        }
    }
    if (HasValidRepair) {
        BtnRepair.Opt("-Disabled")
    } else {
        BtnRepair.Opt("+Disabled")
    }
    if (!g_CurrentServer.Has("id")) {
        return
    }
    Info := GetLocalPatchInfo()
    IsPatched := Info["isPatched"]
    UpdateBranches := GetPatchUpdates(g_CurrentServer)
    if (UpdateBranches.Length > 0) {
        BtnUpdate.Opt("-Hidden")
        BtnUpdate.Opt("-Disabled")
        BtnChinese.Opt("+Hidden")
    } else {
        BtnUpdate.Opt("+Hidden")
        BtnChinese.Opt("-Hidden")
        BtnChinese.Opt(IsPatched == 1 ? "+Disabled" : "-Disabled")
    }
    BtnRestore.Opt("-Disabled")
    if (EditInstallPath.Value) {
        BtnReset.Opt("-Disabled")
        if (UpdateBranches.Length > 0) {
            BtnUpdate.Opt("+Default")
            BtnUpdate.Focus()
        } else if (IsPatched != 1) {
            BtnChinese.Opt("+Default")
            BtnChinese.Focus()
        } else {
            BtnRestore.Opt("+Default")
            BtnRestore.Focus()
        }
    } else {
        BtnReset.Opt("+Disabled")
        BtnScan.Opt("+Default")
        BtnScan.Focus()
    }
}

SetStatusBarText(StatusMessage := "") {
    global MainStatusBar
    static ClearFunc := () => MainStatusBar.SetText("")
    if (StatusMessage != "") {
        MainStatusBar.SetText("`t" . StatusMessage)
        SetTimer(ClearFunc, -2000)
    } else {
        SetTimer(ClearFunc, 0)
        ClearFunc()
    }
}

AddTooltip(ControlObj, TipText := "", DurationMs := 3000) {
    static TooltipsMap := Map()
    static IsTracking := false
    static CurrentHwnd := 0
    static SuppressedHwnd := 0
    static PendingTimerFn := 0
    static HideTimerFn := 0
    ClearTimers() {
        if PendingTimerFn {
            SetTimer PendingTimerFn, 0
            PendingTimerFn := 0
        }
        if HideTimerFn {
            SetTimer HideTimerFn, 0
            HideTimerFn := 0
        }
    }
    DismissToolTip(TargetHwnd) {
        ClearTimers()
        ToolTip()
        SuppressedHwnd := TargetHwnd
    }
    ShowTip(TargetHwnd) {
        PendingTimerFn := 0
        MouseGetPos , , &CurrentWin, &HoverHwnd, 2
        if (HoverHwnd == TargetHwnd && TargetHwnd != SuppressedHwnd) {
            item := TooltipsMap[TargetHwnd]
            ToolTip item.text
            HideTimerFn := () => ToolTip()
            SetTimer HideTimerFn, -item.duration
        }
    }
    OnMouseMove(wParam, lParam, msg, hwnd) {
        global g_KeepTip
        MouseGetPos , , &HoverWin, &HoverHwnd, 2
        if (SuppressedHwnd && HoverHwnd != SuppressedHwnd) {
            SuppressedHwnd := 0
        }
        if (HoverHwnd != CurrentHwnd) {
            CurrentHwnd := HoverHwnd
            ClearTimers()
            if (g_KeepTip) {
                return
            }
            if (TooltipsMap.Has(HoverHwnd) && HoverHwnd != SuppressedHwnd) {
                PendingTimerFn := ShowTip.Bind(HoverHwnd)
                SetTimer PendingTimerFn, -300
            } else {
                ToolTip()
            }
        }
    }
    if (TipText == "") {
        if TooltipsMap.Has(ControlObj.Hwnd) {
            TooltipsMap.Delete(ControlObj.Hwnd)
        }
        return
    }
    TooltipsMap[ControlObj.Hwnd] := {
        text: TipText,
        duration: DurationMs
    }
    if ControlObj.HasMethod("OnEvent") {
        try {
            ControlObj.OnEvent("Click", (*) => DismissToolTip(ControlObj.Hwnd))
        }
    }
    if (!IsTracking) {
        OnMessage(0x0200, OnMouseMove)
        IsTracking := true
    }
}

FormatFileSize(Bytes) {
    NumericBytes := SafeNumber(Bytes, 0)
    if (NumericBytes <= 0) {
        return "0 B"
    }
    if (NumericBytes < 1024) {
        return NumericBytes . " B"
    } else if (NumericBytes < 1048576) {
        return Format("{:.2f} KB", NumericBytes / 1024)
    } else if (NumericBytes < 1073741824) {
        return Format("{:.2f} MB", NumericBytes / 1048576)
    } else {
        return Format("{:.2f} GB", NumericBytes / 1073741824)
    }
}

WriteFileAtomic(FilePath, TextContent := "") {
    TmpFile := FilePath . ".tmp"
    try {
        if FileExist(TmpFile) {
            FileDelete(TmpFile)
        }
        FileObj := FileOpen(TmpFile, "w", "UTF-8-RAW")
        FileObj.Write(TextContent)
        FileObj.Close()
        if FileExist(FilePath) {
            ; [F1] 目标可能被前一轮汉化设置为只读（空文件占位动作等场景），先清除再覆盖
            ClearFileReadOnly(FilePath)
            FileDelete(FilePath)
        }
        FileMove(TmpFile, FilePath, 1)
        return true
    } catch {
        if FileExist(TmpFile) {
            try {
                FileDelete(TmpFile)
            }
        }
        return false
    }
}

HashFileMd5(FilePath) {
    if (!FileExist(FilePath)) {
        return ""
    }
    try {
        f := FileOpen(FilePath, "r")
        if (!f) {
            return ""
        }
        if (f.Length == 0) {
            f.Close()
            return "d41d8cd98f00b204e9800998ecf8427e"
        }
        hProv := 0
        if !DllCall("Advapi32\CryptAcquireContextW", "Ptr*", &hProv, "Ptr", 0, "Ptr", 0, "UInt", 1, "UInt", 0xF0000000) {
            f.Close()
            return ""
        }
        hHash := 0
        if !DllCall("Advapi32\CryptCreateHash", "Ptr", hProv, "UInt", 0x8003, "Ptr", 0, "UInt", 0, "Ptr*", &hHash) {
            DllCall("Advapi32\CryptReleaseContext", "Ptr", hProv, "UInt", 0)
            f.Close()
            return ""
        }
        BufSize := 1024 * 1024
        ReadBuf := Buffer(BufSize)
        while (!f.AtEOF) {
            BytesRead := f.RawRead(ReadBuf, BufSize)
            if (BytesRead == 0) {
                break
            }
            DllCall("Advapi32\CryptHashData", "Ptr", hHash, "Ptr", ReadBuf, "UInt", BytesRead, "UInt", 0)
        }
        f.Close()
        HashLen := 16
        HashBuf := Buffer(HashLen)
        MD5String := ""
        if DllCall("Advapi32\CryptGetHashParam", "Ptr", hHash, "UInt", 2, "Ptr", HashBuf, "UInt*", &HashLen, "UInt", 0) {
            loop HashLen {
                MD5String .= Format("{:02x}", NumGet(HashBuf, A_Index - 1, "UChar"))
            }
        }
        DllCall("Advapi32\CryptDestroyHash", "Ptr", hHash)
        DllCall("Advapi32\CryptReleaseContext", "Ptr", hProv, "UInt", 0)
        return StrLower(MD5String)
    } catch {
        return ""
    }
}

; ==============================================================================
; 只读属性辅助模块（新增）
; Windows 下 FileCopy 会保留只读属性，FileDelete / FileCopy 覆盖 / DirDelete
; 对只读目标均会失败，故所有删除与覆盖动作前必须先清除只读，写入完成后按配置回设。
; ==============================================================================

; 布尔值安全解析：兼容 1/0、true/false、"true"/"false" 等形式
SafeBool(Val, DefaultVal := false) {
    if (Val = 1 || Val = "true") {
        return true
    }
    if (Val = 0 || Val = "false" || Val = "") {
        return false
    }
    return DefaultVal
}

; 判断文件是否具有只读属性
FileIsReadOnly(FilePath) {
    if (!FileExist(FilePath)) {
        return false
    }
    try {
        return InStr(FileGetAttrib(FilePath), "R") ? true : false
    } catch {
        return false
    }
}

; 设置/清除文件只读属性；文件被占用时失败返回 false
SetFileReadOnly(FilePath, IsReadOnly) {
    if (!FileExist(FilePath)) {
        return false
    }
    try {
        HasR := InStr(FileGetAttrib(FilePath), "R") ? true : false
        if (IsReadOnly != HasR) {
            FileSetAttrib(IsReadOnly ? "+R" : "-R", FilePath)
        }
        return true
    } catch {
        return false
    }
}

; 清除文件只读属性（删除/覆盖前调用）
ClearFileReadOnly(FilePath) {
    return SetFileReadOnly(FilePath, false)
}

; 强制删除文件：先清只读再删；文件不存在视为成功
ForceDeleteFile(FilePath) {
    if (!FileExist(FilePath)) {
        return true
    }
    ClearFileReadOnly(FilePath)
    try {
        FileDelete(FilePath)
        return true
    } catch {
        return false
    }
}

; 强制删除目录：递归清除内部全部文件只读属性后再删除，防止 DirDelete 失败残留
ForceDeleteDirectory(DirPath) {
    if (!DirExist(DirPath)) {
        return true
    }
    try {
        loop files, DirPath . "\*.*", "R" {
            try {
                ClearFileReadOnly(A_LoopFileFullPath)
            }
        }
    }
    try {
        DirDelete(DirPath, 1)
    }
    return !DirExist(DirPath)
}

HashStringMd5(Text) {
    if (Text == "") {
        return "d41d8cd98f00b204e9800998ecf8427e"
    }
    try {
        StrLenBytes := StrPut(Text, "UTF-8") - 1
        if (StrLenBytes <= 0) {
            return "d41d8cd98f00b204e9800998ecf8427e"
        }
        Buf := Buffer(StrLenBytes)
        StrPut(Text, Buf, StrLenBytes, "UTF-8")
        hProv := 0
        if !DllCall("Advapi32\CryptAcquireContextW", "Ptr*", &hProv, "Ptr", 0, "Ptr", 0, "UInt", 1, "UInt", 0xF0000000) {
            return ""
        }
        hHash := 0
        if !DllCall("Advapi32\CryptCreateHash", "Ptr", hProv, "UInt", 0x8003, "Ptr", 0, "UInt", 0, "Ptr*", &hHash) {
            DllCall("Advapi32\CryptReleaseContext", "Ptr", hProv, "UInt", 0)
            return ""
        }
        DllCall("Advapi32\CryptHashData", "Ptr", hHash, "Ptr", Buf, "UInt", StrLenBytes, "UInt", 0)
        HashLen := 16
        HashBuf := Buffer(HashLen)
        MD5String := ""
        if DllCall("Advapi32\CryptGetHashParam", "Ptr", hHash, "UInt", 2, "Ptr", HashBuf, "UInt*", &HashLen, "UInt", 0) {
            loop HashLen {
                MD5String .= Format("{:02x}", NumGet(HashBuf, A_Index - 1, "UChar"))
            }
        }
        DllCall("Advapi32\CryptDestroyHash", "Ptr", hHash)
        DllCall("Advapi32\CryptReleaseContext", "Ptr", hProv, "UInt", 0)
        return StrLower(MD5String)
    } catch {
        return ""
    }
}

SafeNumber(Val, DefaultVal := 0) {
    return IsNumber(Val) ? Number(Val) : DefaultVal
}

SafeString(Val, DefaultVal := "") {
    return (Val is Primitive) ? String(Val) : DefaultVal
}

SafeGet(Obj, Key, DefaultValue := "") {
    if ((Type(Obj) == "Map" || Type(Obj) == "Array") && Obj.Has(Key)) {
        return Obj[Key]
    }
    return DefaultValue
}

SafeIniRead(Filename, Section, Key, Default := "") {
    if !FileExist(Filename) {
        return Default
    }
    try {
        return IniRead(Filename, Section, Key, Default)
    } catch {
        return Default
    }
}

SafeIniReadSections(Filename) {
    if !FileExist(Filename) {
        return ""
    }
    try {
        return IniRead(Filename)
    } catch {
        return ""
    }
}

SafeIniWrite(Value, Filename, Section, Key) {
    try {
        IniWrite(Value, Filename, Section, Key)
        return true
    } catch {
        return false
    }
}

GetLocalCachePath(Act) {
    global g_PatchesCacheDir
    FileNameOnly := ""
    if (Type(Act) == "Map") {
        if (Act.Has("file_name")) {
            FileNameOnly := SafeString(Act["file_name"])
        } else if (Act.Has("filename")) {
            FileNameOnly := SafeString(Act["filename"])
        }
    } else {
        FileNameOnly := SafeString(Act)
    }
    FileNameOnly := LTrim(StrReplace(FileNameOnly, "/", "\"), "\")
    PureName := ""
    if (FileNameOnly != "") {
        SplitPath(FileNameOnly, &PureName)
    }
    if (PureName == "" || InStr(PureName, "..")) {
        return ""
    }
    return PathUtil.Normalize(A_ScriptDir . "\" . g_PatchesCacheDir . "\" . PureName)
}

NormalizeServerConfig(ServersArray) {
    SafeList := []
    if (Type(ServersArray) != "Array") {
        return SafeList
    }
    for Srv in ServersArray {
        if (Type(Srv) != "Map") {
            continue
        }
        SafeSrv := Map("id", SafeNumber(SafeGet(Srv, "id", 1), 1), "name", SafeString(SafeGet(Srv, "name", "未知服务器"), "未知服务器"), "display", SafeString(SafeGet(Srv, "display", "未知服务器"), "未知服务器"), "steam_url", SafeString(SafeGet(Srv, "steam_url", "")), "purple_url", SafeString(SafeGet(Srv, "purple_url", "")), "keywords", SafeGet(Srv, "keywords", [
            "AION"
        ]), "patch_branches", [], "repair_config", [])
        Branches := SafeGet(Srv, "patch_branches", [])
        if (Type(Branches) == "Array") {
            for Br in Branches {
                if (Type(Br) != "Map") {
                    continue
                }
                SafeBr := Map("id", SafeNumber(SafeGet(Br, "id", 1), 1), "target_language", SafeString(SafeGet(Br, "target_language", "")), "source", SafeString(SafeGet(Br, "source", "default"), "default"), "auther", SafeString(SafeGet(Br, "auther", "")), "latest_patch_version", SafeString(SafeGet(Br, "latest_patch_version", "1.0.0.0"), "1.0.0.0"), "changelog", SafeString(SafeGet(Br, "changelog", "")), "release_timestamp", SafeNumber(SafeGet(Br, "release_timestamp", 0), 0), "actions", [])
                Actions := SafeGet(Br, "actions", [])
                if (Type(Actions) == "Array") {
                    for Act in Actions {
                        if (Type(Act) != "Map") {
                            continue
                        }
                        RemoteFile := ExtractActionRemoteFile(Act)
                        FileNameVal := ExtractActionFileName(Act, RemoteFile)
                        ActType := SafeString(SafeGet(Act, "type", "add"), "add")
                        ; add/replace 必须带文件名；防路径穿越
                        if ((ActType == "add" || ActType == "replace") && FileNameVal == "") {
                            continue
                        }
                        if (InStr(FileNameVal, "\") || InStr(FileNameVal, "/") || InStr(FileNameVal, "..")) {
                            continue
                        }
                        ; 完整 URL 直连，相对路径按仓库资源处理
                        IsRemoteUrl := InStr(RemoteFile, "://") ? true : false
                        CleanRemoteUrl := StrReplace(RemoteFile, "\", "/")
                        if (!IsRemoteUrl) {
                            CleanRemoteUrl := RegExReplace(CleanRemoteUrl, "i)^https?://", "")
                            CleanRemoteUrl := LTrim(CleanRemoteUrl, "/")
                        }
                        CleanTargetPath := StrReplace(SafeString(SafeGet(Act, "target_relative_path", "")), "/", "\")
                        CleanTargetPath := LTrim(CleanTargetPath, "\")
                        ; 空 target_relative_path 会导致 remove 动作误删安装根目录，必须拦截
                        if (CleanTargetPath == "" || InStr(CleanTargetPath, "..")) {
                            continue
                        }
                        ActMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
                        ActSize := SafeNumber(SafeGet(Act, "file_size", 0), 0)
                        ; [A1] readonly + ignore_verify 键（服务端可对游戏运行时会写入的 ini 类文件设 ignore_verify: true，
                        ; 仅影响 GetLocalPatchInfo 失效检测的 MD5 对比；修复/覆盖链路不受影响）
                        SafeAct := Map("type", ActType, "file_name", FileNameVal, "remote_file_name", CleanRemoteUrl, "target_relative_path", CleanTargetPath, "file_md5", ActMd5, "file_size", ActSize, "hide", SafeGet(Act, "hide", false), "is_remote_url", IsRemoteUrl, "delta_patch_info", ParseDeltaPatchInfo(ActMd5, ActSize, SafeGet(Act, "delta_patch_info", "")), "readonly", SafeBool(SafeGet(Act, "readonly", false)), "ignore_verify", SafeBool(SafeGet(Act, "ignore_verify", false)))
                        SafeBr["actions"].Push(SafeAct)
                    }
                }
                SafeSrv["patch_branches"].Push(SafeBr)
            }
        }
        RepairCfgs := SafeGet(Srv, "repair_config", [])
        if (Type(RepairCfgs) == "Array") {
            for RC in RepairCfgs {
                if (Type(RC) != "Map") {
                    continue
                }
                SafeRC := Map("actions", [])
                RCActions := SafeGet(RC, "actions", [])
                if (Type(RCActions) == "Array") {
                    for Act in RCActions {
                        if (Type(Act) != "Map") {
                            continue
                        }
                        RemoteFile := ExtractActionRemoteFile(Act)
                        FileNameVal := ExtractActionFileName(Act, RemoteFile)
                        ActType := SafeString(SafeGet(Act, "type", "add"), "add")
                        if ((ActType == "add" || ActType == "replace") && FileNameVal == "") {
                            continue
                        }
                        if (InStr(FileNameVal, "\") || InStr(FileNameVal, "/") || InStr(FileNameVal, "..")) {
                            continue
                        }
                        IsRemoteUrl := InStr(RemoteFile, "://") ? true : false
                        CleanRemoteUrl := StrReplace(RemoteFile, "\", "/")
                        if (!IsRemoteUrl) {
                            CleanRemoteUrl := RegExReplace(CleanRemoteUrl, "i)^https?://", "")
                            CleanRemoteUrl := LTrim(CleanRemoteUrl, "/")
                        }
                        CleanTargetPath := StrReplace(SafeString(SafeGet(Act, "target_relative_path", "")), "/", "\")
                        CleanTargetPath := LTrim(CleanTargetPath, "\")
                        if (CleanTargetPath == "" || InStr(CleanTargetPath, "..")) {
                            continue
                        }
                        ; [A2] 修复配置动作同样补充 readonly + ignore_verify 键（独立构造语句）
                        SafeAct := Map("type", ActType, "file_name", FileNameVal, "remote_file_name", CleanRemoteUrl, "target_relative_path", CleanTargetPath, "file_md5", StrLower(SafeString(SafeGet(Act, "file_md5", ""))), "file_size", SafeNumber(SafeGet(Act, "file_size", 0), 0), "hide", SafeGet(Act, "hide", false), "is_remote_url", IsRemoteUrl, "delta_patch_info", [], "readonly", SafeBool(SafeGet(Act, "readonly", false)), "ignore_verify", SafeBool(SafeGet(Act, "ignore_verify", false)))
                        SafeRC["actions"].Push(SafeAct)
                    }
                }
                SafeSrv["repair_config"].Push(SafeRC)
            }
        }
        SafeList.Push(SafeSrv)
    }
    return SafeList
}

; ==============================================================================
; 8. 弹窗与视图组件模块
; ==============================================================================
ShowAppUpdateDialog(ChangelogText, DownloadUrlMain, DownloadUrlMinor, IsForceUpdate := false, OnCloseCallback := "") {
    global g_ClientUpdateData, g_DialogCallbacks, MainGui
    MsgId := 1001
    UpdateGui := Gui("+Owner" . MainGui.Hwnd, "更新提示")
    UpdateGui.SetFont("s9", "Microsoft YaHei UI")
    LatestVersion := (Type(g_ClientUpdateData) == "Map" && g_ClientUpdateData.Has("latest_client_version")) ? "发现新版本 v" . SafeString(g_ClientUpdateData["latest_client_version"]) . "。" : "发现新版本。"
    if (IsForceUpdate) {
        UpdateGui.Add("Text", "x15 y20 w410", "当前版本过低，必须升级为最新版本才能使用。").SetFont("s10 bold")
    } else {
        UpdateGui.Add("Text", "x15 y20 w410", LatestVersion).SetFont("s10 bold")
    }
    UpdateGui.Add("Edit", "x15 y45 w420 h174 ReadOnly", ChangelogText)
    BtnDownloadMinor := UpdateGui.Add("Button", "x336 y232 w100 h30", "GitHub 下载")
    BtnDownloadMain := UpdateGui.Add("Button", "x224 y232 w100 h30 Default", "主线路下载")
    BtnDownloadMain.OnEvent("Click", (*) => (DownloadUrlMain != "" ? Run(DownloadUrlMain) : false))
    BtnDownloadMinor.OnEvent("Click", (*) => (DownloadUrlMinor != "" ? Run(DownloadUrlMinor) : false))
    CloseDialog(Result := 0) {
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        UpdateGui.Destroy()
        if (IsForceUpdate) {
            ExitApp()
        } else {
            RefreshUi()
        }
        if (OnCloseCallback) {
            OnCloseCallback()
        }
    }
    g_DialogCallbacks[MsgId] := CloseDialog
    UpdateGui.OnEvent("Close", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    UpdateGui.OnEvent("Escape", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    UpdateGui.Show("w450 h275")
    BtnDownloadMain.Focus()
    MainGui.Opt("+Disabled")
}

ShowBulletinDialog(ContentText, BulletinVersion, OnCloseCallback := "") {
    global g_DialogCallbacks, g_LastSeenBulletinVersion, MainGui
    MsgId := 1002
    BulletinGui := Gui("+Owner" . MainGui.Hwnd, "最新公告")
    BulletinGui.SetFont("s9", "Microsoft YaHei UI")
    BulletinGui.Add("Edit", "x15 y20 w420 h197 ReadOnly -WantReturn", ContentText)
    BtnConfirm := BulletinGui.Add("Button", "x336 y232 w100 h30 Default", "我知道了")
    g_LastSeenBulletinVersion := BulletinVersion
    CloseDialog(*) {
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        BulletinGui.Destroy()
        RefreshUi()
        if (OnCloseCallback) {
            OnCloseCallback()
        }
    }
    g_DialogCallbacks[MsgId] := CloseDialog
    BtnConfirm.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 1, , MainGui.Hwnd))
    BulletinGui.OnEvent("Close", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    BulletinGui.Show("w450 h275")
    BtnConfirm.Focus()
    MainGui.Opt("+Disabled")
    SaveAllConfig()
}

ShowConfirmDialog(Text, Callback := "") {
    global g_DialogCallbacks, g_IsPatching, MainGui
    MsgId := 1003
    ConfirmGui := Gui("+Owner" . MainGui.Hwnd, "提示")
    ConfirmGui.SetFont("s9", "Microsoft YaHei UI")
    ConfirmGui.Add("Text", "x15 y20 w420 h60", Text)
    BtnCancel := ConfirmGui.Add("Button", "x352 y107 w84 h30", "取消")
    BtnConfirm := ConfirmGui.Add("Button", "x239 y107 w100 h30 Default", "确认")
    CloseDialog(UserChoice) {
        if (!UserChoice) {
            g_IsPatching := false
        }
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        ConfirmGui.Destroy()
        RefreshUi()
        if (Callback) {
            Callback(UserChoice)
        }
    }
    g_DialogCallbacks[MsgId] := CloseDialog
    BtnConfirm.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 1, , MainGui.Hwnd))
    BtnCancel.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    ConfirmGui.OnEvent("Close", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    ConfirmGui.Show("w450 h150")
    BtnConfirm.Focus()
    MainGui.Opt("+Disabled")
}

ShowMessageDialog(Text, Callback := "") {
    global g_DialogCallbacks, MainGui, g_IsPatching
    MsgId := 1004
    MessageGui := Gui("+Owner" . MainGui.Hwnd, "提示")
    MessageGui.SetFont("s9", "Microsoft YaHei UI")
    MessageGui.Add("Text", "x15 y20 w410 h70", Text)
    BtnConfirm := MessageGui.Add("Button", "x336 y107 w100 h30 Default", "确认")
    CloseDialog(*) {
        g_IsPatching := false
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        MessageGui.Destroy()
        RefreshUi()
        if (Callback) {
            Callback()
        }
    }
    g_DialogCallbacks[MsgId] := CloseDialog
    BtnConfirm.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 1, , MainGui.Hwnd))
    MessageGui.OnEvent("Close", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    MessageGui.Show("w450 h150")
    BtnConfirm.Focus()
    MainGui.Opt("+Disabled")
}

; ==============================================================================
; 补丁选择列表说明提示：
; 选中行时在鼠标位置显示该分支完整 changelog（持续显示，不受鼠标移动影响），
; 对话框销毁时统一调用 ClearBranchTip() 清除并复位全局豁免标志。
; ==============================================================================
ShowBranchTip(Branches, RealIdx, IsUpdateList) {
    global g_KeepTip
    if (RealIdx < 1 || RealIdx > Branches.Length) {
        return
    }
    BranchObj := IsUpdateList ? Branches[RealIdx].Branch : Branches[RealIdx]
    Raw := SafeString(SafeGet(BranchObj, "changelog", ""))
    TipText := ""
    if (Raw != "") {
        TipText := StrReplace(Raw, "`r`n", "`n")
        TipText := StrReplace(TipText, "`r", "`n")
        Header := RTrim(SafeString(SafeGet(BranchObj, "source", "")) . " - " . SafeString(SafeGet(BranchObj, "latest_patch_version", "")) . " - " . SafeString(SafeGet(BranchObj, "auther", "")))
        if (Header != "") {
            TipText := Header . "`n" . TipText
        }
        if (StrLen(TipText) > 600) {
            TipText := SubStr(TipText, 1, 600) . "…"
        }
    }
    if (TipText != "") {
        g_KeepTip := true
        ToolTip(TipText)
    } else {
        g_KeepTip := false
        ToolTip()
    }
}

ClearBranchTip() {
    global g_KeepTip
    g_KeepTip := false
    ToolTip()
}

ShowMultiBranchDialog(Branches, Callback := "", IsUpdateList := false) {
    global g_CurrentServer, MainGui, g_IsPatching
    ChoiceGui := Gui("+Owner" . MainGui.Hwnd, "选择补丁")
    ChoiceGui.SetFont("s9", "Microsoft YaHei UI")
    TipText := IsUpdateList ? "当前汉化补丁有更新。" : ("选择 AION2 " . g_CurrentServer["name"] . " 汉化补丁，不同补丁游戏内翻译完成度可能不同。")
    ChoiceGui.Add("Text", "x15 y15 w490 h25", TipText).SetFont("s10 bold")
    LV := ChoiceGui.Add("ListView", "x15 y45 w490 h172 -Multi", [
        "补丁信息",
        "作者",
        "版本",
        "文件大小",
        "更新时间",
        "补丁说明"
    ])
    LV_ApplyExplorerTheme(LV)
    for Index, Item in Branches {
        BranchObj := IsUpdateList ? Item.Branch : Item
        TsVal := SafeGet(BranchObj, "release_timestamp", 0)
        ReleaseTime := "未知"
        if (IsNumber(TsVal) && TsVal > 0) {
            try {
                ReleaseTime := FormatTime(DateAdd("19700101000000", TsVal + DateDiff(A_Now, A_NowUTC, "Seconds"), "Seconds"), "yyyy-MM-dd HH:mm:ss")
            }
        }
        if (IsUpdateList) {
            VerStr := Item.LocalVersion . " -> " . Item.LatestVersion
        } else {
            VerStr := BranchObj.Has("latest_patch_version") ? SafeString(BranchObj["latest_patch_version"]) : "1.0.0.0"
        }
        Src := BranchObj.Has("source") ? SafeString(BranchObj["source"]) : "default"
        PatchSizeStr := GetBranchSizeDisplayText(BranchObj)
        Auther := SafeString(SafeGet(BranchObj, "auther", ""))
        ChangeLog := ChangeLogToListText(SafeString(SafeGet(BranchObj, "changelog", "")))
        RowNumber := LV.Add("", Src, Auther, VerStr, PatchSizeStr, ReleaseTime, ChangeLog)
        LV_SetItemLParam(LV.Hwnd, RowNumber, Index)
    }
    LV_AutoSizeAll(LV)
    ConfirmBtnText := IsUpdateList ? "确认更新" : "确认"
    BtnCancel := ChoiceGui.Add("Button", "x422 y232 w84 h30", "取消")
    BtnConfirm := ChoiceGui.Add("Button", "x309 y232 w100 h30 +Disabled", ConfirmBtnText)
    LV.OnEvent("ItemSelect", OnLVItemSelect)
    BtnConfirm.OnEvent("Click", (*) => HandleSubmit(1))
    BtnCancel.OnEvent("Click", (*) => HandleSubmit(0))
    ChoiceGui.OnEvent("Close", (*) => HandleSubmit(0))
    OnLVItemSelect(GuiCtrl, Item, Selected) {
        if (GuiCtrl.GetNext(0) > 0) {
            BtnConfirm.Opt("-Disabled")
            BtnConfirm.Opt("+Default")
            RealIdx := LV_GetItemLParam(LV.Hwnd, GuiCtrl.GetNext(0))
            ShowBranchTip(Branches, RealIdx, IsUpdateList)
        } else {
            BtnConfirm.Opt("+Disabled")
            ClearBranchTip()
        }
    }
    sortState := {
        col: 0,
        desc: false
    }
    LV.OnEvent("ColClick", SortListView.Bind(sortState))
    SortListView(state, Ctrl, Column) {
        if (state.col == Column) {
            state.desc := !state.desc
        } else {
            state.col := Column
            state.desc := false
        }
        try {
            if (state.desc) {
                Ctrl.ModifyCol(Column, "SortDesc")
            } else {
                Ctrl.ModifyCol(Column, "Sort")
            }
            LV_SetHeaderSortArrow(Ctrl, Column, state.desc)
        }
    }
    HandleSubmit(IsConfirmed) {
        if (IsConfirmed && !BtnConfirm.Enabled) {
            return
        }
        SelectedBranch := ""
        if (IsConfirmed == 1) {
            RowNumber := LV.GetNext(0)
            if (RowNumber) {
                RealIdx := LV_GetItemLParam(LV.Hwnd, RowNumber)
                if (RealIdx > 0 && RealIdx <= Branches.Length) {
                    SelectedBranch := IsUpdateList ? Branches[RealIdx].Branch : Branches[RealIdx]
                }
            }
        }
        ClearBranchTip()
        if (IsConfirmed) {
            MainGui.Opt("-Disabled")
            try {
                WinActivate("ahk_id " MainGui.Hwnd)
            }
            ChoiceGui.Destroy()
        } else {
            g_IsPatching := false
            MainGui.Opt("-Disabled")
            try {
                WinActivate("ahk_id " MainGui.Hwnd)
            }
            ChoiceGui.Destroy()
            RefreshUi()
        }
        if (Callback) {
            Callback(SelectedBranch)
        }
    }
    ChoiceGui.Show("w520 h275")
    MainGui.Opt("+Disabled")
}

ShowMultiPathDialog(ValidGames, Callback := "") {
    global g_CurrentServer, MainGui, g_IsPatching
    ChoiceGui := Gui("+Owner" . MainGui.Hwnd, "选择游戏目录")
    ChoiceGui.SetFont("s9", "Microsoft YaHei UI")
    ChoiceGui.Add("Text", "x15 y15 w490 h25", "选择 AION2 " . g_CurrentServer["name"] . " 安装目录：").SetFont("s10 bold")
    LV := ChoiceGui.Add("ListView", "x15 y45 w490 h172 -Multi", [
        "名称",
        "安装目录",
        "查找方式"
    ])
    LV_ApplyExplorerTheme(LV)
    for Index, Game in ValidGames {
        RawMethod := Game.HasOwnProp("ScanMethod") ? Game.ScanMethod : (Type(Game) == "Map" && Game.Has("ScanMethod") ? Game["ScanMethod"] : "")
        if (RawMethod == "reg_uninstall") {
            ScanMethodStr := "注册表卸载项"
        } else if (RawMethod == "reg_plaync") {
            ScanMethodStr := "PlayNC 注册表"
        } else if (RawMethod == "steam_library") {
            ScanMethodStr := "Steam 库文件"
        } else {
            ScanMethodStr := RawMethod
        }
        RowNumber := LV.Add("", Game.SoftwareDisplayName, Game.GameInstallPath, ScanMethodStr)
        LV_SetItemLParam(LV.Hwnd, RowNumber, Index)
    }
    LV_AutoSizeAll(LV)
    BtnCancel := ChoiceGui.Add("Button", "x422 y232 w84 h30", "取消")
    BtnConfirm := ChoiceGui.Add("Button", "x309 y232 w100 h30 +Disabled", "确认")
    LV.OnEvent("ItemSelect", OnLVItemSelect)
    BtnConfirm.OnEvent("Click", (*) => HandleSubmit(1))
    BtnCancel.OnEvent("Click", (*) => HandleSubmit(0))
    ChoiceGui.OnEvent("Close", (*) => HandleSubmit(0))
    OnLVItemSelect(GuiCtrl, Item, Selected) {
        if (GuiCtrl.GetNext(0) > 0) {
            BtnConfirm.Opt("-Disabled")
            BtnConfirm.Opt("+Default")
        } else {
            BtnConfirm.Opt("+Disabled")
        }
    }
    sortState := {
        col: 0,
        desc: false
    }
    LV.OnEvent("ColClick", SortListView.Bind(sortState))
    SortListView(state, Ctrl, Column) {
        if (state.col == Column) {
            state.desc := !state.desc
        } else {
            state.col := Column
            state.desc := false
        }
        try {
            if (state.desc) {
                Ctrl.ModifyCol(Column, "SortDesc")
            } else {
                Ctrl.ModifyCol(Column, "Sort")
            }
            LV_SetHeaderSortArrow(Ctrl, Column, state.desc)
        }
    }
    HandleSubmit(IsConfirmed) {
        if (IsConfirmed && !BtnConfirm.Enabled) {
            return
        }
        UserChoicePath := ""
        if (IsConfirmed == 1) {
            RowNumber := LV.GetNext(0)
            if (RowNumber) {
                RealIdx := LV_GetItemLParam(LV.Hwnd, RowNumber)
                if (RealIdx > 0 && RealIdx <= ValidGames.Length) {
                    UserChoicePath := ValidGames[RealIdx].GameInstallPath
                }
            }
        }
        g_IsPatching := false
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        ChoiceGui.Destroy()
        RefreshUi()
        if (Callback) {
            Callback(UserChoicePath)
        }
    }
    ChoiceGui.Show("w520 h275")
    MainGui.Opt("+Disabled")
}

LV_SetItemLParam(lv, row, param) {
    static LVM_SETITEMW := 0x104C
    static LVIF_PARAM := 0x0004
    is64 := (A_PtrSize == 8)
    bufSize := is64 ? 88 : 60
    offset_lparam := is64 ? 40 : 32
    lvitem := Buffer(bufSize, 0)
    NumPut("UInt", LVIF_PARAM, lvitem, 0)
    NumPut("Int", row - 1, lvitem, 4)
    NumPut("Ptr", Integer(param), lvitem, offset_lparam)
    return SendMessage(LVM_SETITEMW, 0, lvitem.Ptr, lv)
}

LV_GetItemLParam(lv, row) {
    static LVM_GETITEMW := 0x104B
    static LVIF_PARAM := 0x0004
    is64 := (A_PtrSize == 8)
    bufSize := is64 ? 88 : 60
    offset_lparam := is64 ? 40 : 32
    lvitem := Buffer(bufSize, 0)
    NumPut("UInt", LVIF_PARAM, lvitem, 0)
    NumPut("Int", row - 1, lvitem, 4)
    SendMessage(LVM_GETITEMW, 0, lvitem.Ptr, lv)
    return NumGet(lvitem, offset_lparam, "Ptr")
}

LV_ApplyExplorerTheme(LV) {
    try {
        DllCall("uxtheme\SetWindowTheme", "ptr", LV.Hwnd, "str", "Explorer", "ptr", 0)
    }
    exStyle := SendMessage(LVM_GETEXTENDEDLISTVIEWSTYLE, 0, 0, LV)
    exStyle |= LVS_EX_FULLROWSELECT
    exStyle |= LVS_EX_DOUBLEBUFFER
    exStyle |= LVS_EX_HEADERDRAGDROP
    exStyle |= LVS_EX_INFOTIP
    exStyle |= LVS_EX_LABELTIP
    SendMessage(LVM_SETEXTENDEDLISTVIEWSTYLE, 0, exStyle, LV)
}

LV_SetHeaderSortArrow(LV, sort_col, desc := false) {
    hHeader := SendMessage(LVM_GETHEADER, 0, 0, LV)
    if !hHeader {
        return
    }
    hdi_size := (A_PtrSize == 8) ? 72 : 48
    fmt_offset := (A_PtrSize == 8) ? 28 : 20
    hdi := Buffer(hdi_size, 0)
    col_count := LV.GetCount("Col")
    loop col_count {
        col_index0 := A_Index - 1
        NumPut("UInt", HDI_FORMAT, hdi, 0)
        ok := DllCall("SendMessage", "ptr", hHeader, "uint", HDM_GETITEM, "ptr", col_index0, "ptr", hdi.Ptr, "ptr")
        if !ok {
            continue
        }
        fmt := NumGet(hdi, fmt_offset, "Int")
        fmt &= ~HDF_SORTUP
        fmt &= ~HDF_SORTDOWN
        if (A_Index == sort_col) {
            fmt |= desc ? HDF_SORTDOWN : HDF_SORTUP
        }
        NumPut("UInt", HDI_FORMAT, hdi, 0)
        NumPut("Int", fmt, hdi, fmt_offset)
        DllCall("SendMessage", "ptr", hHeader, "uint", HDM_SETITEM, "ptr", col_index0, "ptr", hdi.Ptr, "ptr")
    }
}

; ==============================================================================
; 资源加载与卡片 UI 渲染组件
; ==============================================================================
CreateCardControl(GuiObj, OptionsMap) {
    global g_CursorHwndMap
    PosX := OptionsMap.HasProp("x") ? OptionsMap.x : 15
    PosY := OptionsMap.HasProp("y") ? OptionsMap.y : 15
    IconRes := OptionsMap.HasProp("icon") ? OptionsMap.icon : "🚀"
    TitleText := OptionsMap.HasProp("title") ? OptionsMap.title : "默认标题"
    DescText := OptionsMap.HasProp("desc") ? OptionsMap.desc : "默认描述…"
    TargetUrl := OptionsMap.HasProp("url") ? OptionsMap.url : ""
    CardWidth := OptionsMap.HasProp("width") ? OptionsMap.width : 536
    CardHeight := OptionsMap.HasProp("height") ? OptionsMap.height : 75
    ShowBorder := OptionsMap.HasProp("border") ? OptionsMap.border : true
    Card := {
        Url: TargetUrl
    }
    ClickHandler := (*) => (Card.Url != "" ? Run(Card.Url) : false)
    if (ShowBorder) {
        GuiObj.Add("GroupBox", Format("x{} y{} w{} h{}", PosX, PosY, CardWidth, CardHeight))
    }
    if (StrLen(IconRes) <= 4) {
        IconCtrl := GuiObj.Add("Text", Format("x{} y{} w48 h48 +0x100 +0x200 Center BackgroundTrans", PosX + 15, PosY + 18), IconRes).SetFont("s20", "Segoe UI Emoji")
    } else {
        IconCtrl := GuiObj.Add("Picture", Format("x{} y{} w48 h48 +0x100 BackgroundTrans", PosX + 15, PosY + 18), IconRes)
    }
    IconCtrl.OnEvent("Click", ClickHandler)
    g_CursorHwndMap[IconCtrl.Hwnd] := true
    TextX := PosX + 75
    TextW := CardWidth - 85
    GuiObj.Add("Text", Format("x{} y{} w{} c333333 BackgroundTrans", TextX, PosY + 15, TextW), TitleText).SetFont("s10 bold", "Microsoft YaHei")
    GuiObj.Add("Text", Format("x{} y{} w{} c666666 BackgroundTrans", TextX, PosY + 38, TextW), DescText).SetFont("s9 norm", "Microsoft YaHei")
    MaskX := PosX + 2
    MaskY := PosY + 2
    MaskW := CardWidth - 4
    MaskH := CardHeight - 4
    ClickMaskCtrl := GuiObj.Add("Text", Format("x{} y{} w{} h{} +0x100 BackgroundTrans", MaskX, MaskY, MaskW, MaskH), "")
    ClickMaskCtrl.OnEvent("Click", ClickHandler)
    g_CursorHwndMap[ClickMaskCtrl.Hwnd] := true
    Card.IconCtrl := IconCtrl
    Card.MaskCtrl := ClickMaskCtrl
    Card.DefineProp("SetUrl", {
        Call: (this, newUrl) => (this.Url := newUrl)
    })
    return Card
}

; ==============================================================================
; 自定义消息与事件监听
; ==============================================================================
OnMessage(0x0900, HandleDialogEvent)
OnMessage(0x0020, WM_SETCURSOR)

HandleDialogEvent(wParam, lParam, msg, hwnd) {
    global g_DialogCallbacks
    if (g_DialogCallbacks.Has(wParam)) {
        CallbackFunc := g_DialogCallbacks[wParam]
        g_DialogCallbacks.Delete(wParam)
        CallbackFunc(lParam)
    }
}

WM_SETCURSOR(wParam, lParam, msg, hwnd) {
    global g_CursorHwndMap
    static hHandCursor := 0
    if (g_CursorHwndMap.Has(wParam) && g_CursorHwndMap[wParam]) {
        if (!hHandCursor) {
            hHandCursor := DllCall("LoadCursor", "ptr", 0, "int", 32649, "ptr")
        }
        DllCall("SetCursor", "ptr", hHandCursor)
        return true
    }
}

GetWindowFrameOffset(GuiObj) {
    rectWindow := Buffer(16, 0)
    rectClient := Buffer(16, 0)
    DllCall("GetWindowRect", "ptr", GuiObj.Hwnd, "ptr", rectWindow)
    DllCall("GetClientRect", "ptr", GuiObj.Hwnd, "ptr", rectClient)
    winWidth := NumGet(rectWindow, 8, "Int") - NumGet(rectWindow, 0, "Int")
    winHeight := NumGet(rectWindow, 12, "Int") - NumGet(rectWindow, 4, "Int")
    clientWidth := NumGet(rectClient, 8, "Int") - NumGet(rectClient, 0, "Int")
    clientHeight := NumGet(rectClient, 12, "Int") - NumGet(rectClient, 4, "Int")
    offsetW := winWidth - clientWidth
    offsetH := winHeight - clientHeight
    return {
        w: offsetW,
        h: offsetH
    }
}

; ==============================================================================
; 图像与资源加载核心函数
; ==============================================================================
SetPicControlBitmap(PicCtrl, ResourcePath) {
    static STM_SETIMAGE := 0x0172
    static IMAGE_BITMAP := 0
    hBitmap := GetImageResourceHandle(ResourcePath, true)
    if (IsInteger(hBitmap) && hBitmap != 0) {
        SendMessage(STM_SETIMAGE, IMAGE_BITMAP, hBitmap, PicCtrl.Hwnd)
    } else {
        if FileExist(ResourcePath) {
            PicCtrl.Value := ResourcePath
        }
    }
}

GetImageResourceHandle(ResourcePath, ReturnNumericHandle := false) {
    if (!A_IsCompiled) {
        return ResourcePath
    }
    static ResourceMap := Map(
        ".\AutoHotkey\steam.png", "STEAM_PNG",
        ".\AutoHotkey\steamdis.png", "STEAM_DIS_PNG",
        ".\AutoHotkey\purple.png", "PURPLE_PNG",
        ".\AutoHotkey\purpledis.png", "PURPLE_DIS_PNG",
        ".\AutoHotkey\XaoYao.png", "XAOYAO_PNG",
        ".\AutoHotkey\GuGuai.png", "GUGUAI_PNG",
        ".\AutoHotkey\AK.png", "AK_PNG",
        ".\AutoHotkey\GitHub.png", "GitHub_PNG",
        ".\AutoHotkey\WPS.png", "WPS_PNG",
        ".\AutoHotkey\QQGroup.png", "QQGROUP_PNG",
        ".\AutoHotkey\sync.png", "SYNC_PNG",
        ".\AutoHotkey\syncdis.png", "SYNC_DIS_PNG",
        ".\AutoHotkey\diag.png", "DIAG_PNG",
        ".\AutoHotkey\diagdis.png", "DIAG_DIS_PNG",
        ".\AutoHotkey\refresh.png", "REFRESH_PNG",
        ".\AutoHotkey\refreshdis.png", "REFRESH_DIS_PNG"
    )
    ResName := ResourceMap.Has(ResourcePath) ? ResourceMap[ResourcePath] : ResourcePath
    hBitmap := GetResourceHBitmap(ResName)
    if (hBitmap != 0) {
        return ReturnNumericHandle ? Integer(hBitmap) : "HBITMAP:*" . hBitmap
    }
    return ResourcePath
}

GetResourceHBitmap(ResName) {
    static BitmapCache := Map()
    if BitmapCache.Has(ResName) {
        return BitmapCache[ResName]
    }
    hMod := DllCall("GetModuleHandle", "Ptr", 0, "Ptr")
    if (!hMod) {
        return 0
    }
    hRes := DllCall("FindResource", "Ptr", hMod, "Str", ResName, "UInt", 10, "Ptr")
    if (!hRes) {
        return 0
    }
    hData := DllCall("LoadResource", "Ptr", hMod, "Ptr", hRes, "Ptr")
    if (!hData) {
        return 0
    }
    pData := DllCall("LockResource", "Ptr", hData, "Ptr")
    nSize := DllCall("SizeofResource", "Ptr", hMod, "Ptr", hRes, "UInt")
    if (pData && nSize > 0) {
        pStream := DllCall("shlwapi\SHCreateMemStream", "Ptr", pData, "UInt", nSize, "Ptr")
        if (pStream) {
            pGDI := Buffer(A_PtrSize, 0)
            if (DllCall("gdiplus\GdipCreateBitmapFromStream", "Ptr", pStream, "Ptr", pGDI) == 0) {
                pBitmap := NumGet(pGDI, 0, "Ptr")
                hBitmap := 0
                if (pBitmap) {
                    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", pBitmap, "Ptr*", &hBitmap, "UInt", 0)
                    DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
                }
                ObjRelease(pStream)
                if (hBitmap != 0) {
                    BitmapCache[ResName] := hBitmap
                }
                return hBitmap
            }
            ObjRelease(pStream)
        }
    }
    return 0
}

; ==============================================================================
; 诊断数据采集
; ==============================================================================
GetPatchDiagnosticData() {
    global g_CurrentServer, g_InstallPath, g_ProjectName
    DiagReportList := []
    ProcessedPaths := Map()
    if (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("patch_branches") && g_CurrentServer["patch_branches"].Length > 0) {
        for BranchIndex, Branch in g_CurrentServer["patch_branches"] {
            if (!Branch.Has("actions") || Type(Branch["actions"]) != "Array") {
                continue
            }
            ActionsArray := Branch["actions"]
            for ActionIndex, Act in ActionsArray {
                RelPath := SafeGet(Act, "target_relative_path", "")
                if (RelPath == "" || InStr(RelPath, "..")) {
                    continue
                }
                TargetPath := ResolveTargetPath(RelPath)
                PathKey := StrLower(TargetPath)
                if ProcessedPaths.Has(PathKey) {
                    continue
                }
                ProcessedPaths[PathKey] := true
                ; [G5] 新增 file_readonly 字段
                FileInfo := Map("category", "InstallDir", "branch_index", BranchIndex, "action_index", ActionIndex, "relative_path", RelPath, "full_path", TargetPath, "file_exists", false, "file_size", -1, "file_size_formatted", "0 B", "file_md5", "", "file_readonly", false)
                if FileExist(TargetPath) {
                    FileInfo["file_exists"] := true
                    FileInfo["file_size"] := FileGetSize(TargetPath)
                    FileInfo["file_size_formatted"] := FormatFileSize(FileInfo["file_size"])
                    FileInfo["file_md5"] := HashFileMd5(TargetPath)
                    FileInfo["file_readonly"] := FileIsReadOnly(TargetPath)
                }
                DiagReportList.Push(FileInfo)
            }
        }
    }
    BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
    ExcludeBackupTextFile := StrLower(PathUtil.Normalize(BackupBaseDir . "\" . g_ProjectName . " 备份文件夹.txt"))
    if DirExist(BackupBaseDir) {
        BackupBaseDirLen := StrLen(BackupBaseDir)
        loop files, BackupBaseDir . "\*.*", "R" {
            NormalizedLoopPath := PathUtil.Normalize(A_LoopFileFullPath)
            if (StrLower(NormalizedLoopPath) == ExcludeBackupTextFile) {
                continue
            }
            RelPath := SubStr(NormalizedLoopPath, BackupBaseDirLen + 2)
            PathKey := StrLower(NormalizedLoopPath)
            if ProcessedPaths.Has(PathKey) {
                continue
            }
            ProcessedPaths[PathKey] := true
            FileInfo := Map("category", "BackupDir", "relative_path", "rawBackup\" . RelPath, "full_path", NormalizedLoopPath, "file_exists", true, "file_size", A_LoopFileSize, "file_size_formatted", FormatFileSize(A_LoopFileSize), "file_md5", HashFileMd5(NormalizedLoopPath), "file_readonly", FileIsReadOnly(NormalizedLoopPath))
            DiagReportList.Push(FileInfo)
        }
    }
    OtherPatchFiles := [
        g_InstallPath . "\Aion2\Binaries\Win64\dxgi.dll"
    ]
    for FullPath in OtherPatchFiles {
        if (FullPath == "") {
            continue
        }
        NormalizedPath := PathUtil.Normalize(FullPath)
        PathKey := StrLower(NormalizedPath)
        if ProcessedPaths.Has(PathKey) {
            continue
        }
        ProcessedPaths[PathKey] := true
        FileInfo := Map("category", "OtherFiles", "full_path", NormalizedPath, "file_exists", false, "file_size", -1, "file_size_formatted", "0 B", "file_md5", "", "file_readonly", false)
        if FileExist(NormalizedPath) {
            FileInfo["file_exists"] := true
            FileInfo["file_size"] := FileGetSize(NormalizedPath)
            FileInfo["file_size_formatted"] := FormatFileSize(FileInfo["file_size"])
            FileInfo["file_md5"] := HashFileMd5(NormalizedPath)
            FileInfo["file_readonly"] := FileIsReadOnly(NormalizedPath)
        }
        DiagReportList.Push(FileInfo)
    }
    return DiagReportList
}

; ==============================================================================
; 一键修复本地语言环境
; 判断顺序三级递进：目标文件 MD5 → 本地缓存 MD5 → 网络下载（缓存未命中才触网）；
; MD5 结果经 g_DeltaTargetCheckCache 在两个循环间共享，每个文件只哈希一次。
; 两个循环的判断成对存在：第一循环跳过下载的文件在缓存中可能不存在，
; 第二循环若不跳过会误报"未找到本地缓存文件"。
; 已知限制：游戏版本更新后官方文件 MD5 变化，判断不生效（照常下载替换），
; 降级风险由云端 repair_config 与游戏版本同步发布来保证。
; ==============================================================================
ExecuteRepairConfig(ServerMap) {
    global g_IsPatching, g_ConfigCache, g_CurrentServer, g_InstallPath, g_ProjectName, MainStatusBar, g_DeltaTargetCheckCache
    if (!g_InstallPath || !DirExist(g_InstallPath)) {
        ShowMessageDialog("请先确认 AION2 游戏安装目录。")
        return
    }
    if (Type(ServerMap) != "Map" || !ServerMap.Has("repair_config")) {
        ShowMessageDialog("当前服务器未配置修复选项。")
        return
    }
    RepairConfigs := ServerMap["repair_config"]
    if (Type(RepairConfigs) != "Array" || RepairConfigs.Length == 0) {
        ShowMessageDialog("未发现有效的修复配置。")
        return
    }
    g_IsPatching := true
    RefreshUi()
    try {
        KillProcessByFullPath()
        FirstConfig := RepairConfigs[1]
        if (!FirstConfig.Has("actions") || Type(FirstConfig["actions"]) != "Array") {
            throw Error("修复配置格式错误：缺少 actions 动作数组。")
        }
        ActionsArray := FirstConfig["actions"]
        if (ActionsArray.Length == 0) {
            throw Error("修复配置中未包含任何执行动作。")
        }
        ; 重置目标 MD5 缓存：与汉化增量预检共享，入口必须重置
        g_DeltaTargetCheckCache := Map()
        LocalCacheRootDir := PathUtil.Normalize(A_ScriptDir . "\patches")
        if !DirExist(LocalCacheRootDir) {
            DirCreate(LocalCacheRootDir)
        }
        RepairCacheDir := PathUtil.Normalize(LocalCacheRootDir . "\repair")
        if !DirExist(RepairCacheDir) {
            DirCreate(RepairCacheDir)
        }
        SetStatusBarText()
        MainStatusBar.SetText("`t正在检查修复文件的本地缓存与 MD5…")
        EmptyMd5 := "d41d8cd98f00b204e9800998ecf8427e"
        ; ── 第一循环：目标文件官方版本判定 + 缓存校验 + 按需下载（只读不影响 MD5 读取，无需改动）──
        loop ActionsArray.Length {
            Act := ActionsArray[A_Index]
            ActType := SafeGet(Act, "type", "add")
            if ((ActType != "replace" && ActType != "add") || !Act.Has("remote_file_name") || !Act["remote_file_name"]) {
                continue
            }
            if (Act["file_md5"] == EmptyMd5) {
                continue
            }
            RelPath := SafeString(SafeGet(Act, "target_relative_path", ""))
            if (RelPath == "" || InStr(RelPath, "..")) {
                continue
            }
            FinalPath := ResolveTargetPath(RelPath)
            ExpectedMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
            ; ① 目标文件已是官方版本：跳过下载（MD5 结果入缓存，第二循环复用）
            LocalTargetMd5 := GetLocalTargetMd5Cached(FinalPath)
            if (LocalTargetMd5 != "" && ExpectedMd5 != "" && LocalTargetMd5 == ExpectedMd5) {
                SetStatusBarText("文件 [" . Act["file_name"] . "] 已与官方版本一致，跳过下载。")
                continue
            }
            ; ②③ 本地缓存命中则免下载，否则全量下载
            LocalCacheFile := GetRepairCachePath(Act)
            RemoteFileUrl := Act["remote_file_name"]
            NeedsDownload := false
            if (!FileExist(LocalCacheFile)) {
                NeedsDownload := true
            } else {
                if (ExpectedMd5 != "" && HashFileMd5(LocalCacheFile) != ExpectedMd5) {
                    NeedsDownload := true
                }
            }
            if (NeedsDownload) {
                ; ── 缓存未命中才触网：惰性测速（与打补丁链路对齐）──
                EnsureMirrorReady()
                SetStatusBarText("`t正在下载修复文件：" . Act["file_name"])
                SplitPath(LocalCacheFile, &SafeFilename)
                RandomSuffix := A_TickCount . "_" . Random(1000, 9999)
                TmpFile := PathUtil.Normalize(A_Temp . "\" . SafeFilename . "_" . RandomSuffix . ".tmp")
                if FileExist(TmpFile) {
                    FileDelete(TmpFile)
                }
                DownloadSuccess := DownloadDirectFileAsync(RemoteFileUrl, TmpFile, Act)
                if (!DownloadSuccess) {
                    if FileExist(TmpFile) {
                        FileDelete(TmpFile)
                    }
                    throw Error("修复文件 [" . Act["file_name"] . "] 下载失败。")
                }
                if (ExpectedMd5 != "" && HashFileMd5(TmpFile) != ExpectedMd5) {
                    if FileExist(TmpFile) {
                        FileDelete(TmpFile)
                    }
                    throw Error("文件 [" . Act["file_name"] . "] MD5 校验不匹配，修复中止。")
                }
                if FileExist(LocalCacheFile) {
                    FileDelete(LocalCacheFile)
                }
                FileMove(TmpFile, LocalCacheFile, 1)
            }
        }
        ; ── 第二循环：执行动作（remove/delete/add/replace/run 五种类型完整覆盖）──
        FailedFiles := []
        SkippedCount := 0
        FixedCount := 0
        TotalCount := 0
        loop ActionsArray.Length {
            Act := ActionsArray[A_Index]
            RelPath := SafeGet(Act, "target_relative_path", "")
            if (RelPath == "" || InStr(RelPath, "..")) {
                throw Error("非法配置：路径包含非法相对级别跳转 [" . RelPath . "]")
            }
            ActType := SafeString(SafeGet(Act, "type", "add"))
            FinalPath := ResolveTargetPath(RelPath)
            SplitPath(FinalPath, , &FDir)
            try {
                if (ActType == "remove" || ActType == "delete") {
                    if FileExist(FinalPath) {
                        ; [D1] 修复目标可能被汉化补丁设为只读（如 HotfixForNextBoot.ini），强制删除
                        if (!ForceDeleteFile(FinalPath)) {
                            throw Error("文件 [" . Act["file_name"] . "] 删除失败，可能被其他进程占用。")
                        }
                    }
                } else if (ActType == "add" || ActType == "replace") {
                    TotalCount++
                    ActMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
                    if (ActMd5 == EmptyMd5) {
                        if (FileExist(FinalPath) && FileGetSize(FinalPath) == 0) {
                            SkippedCount++
                        } else {
                            if (FDir != "" && !DirExist(FDir)) {
                                DirCreate(FDir)
                            }
                            ; [F1] WriteFileAtomic 内部已对只读目标做防御
                            WriteFileAtomic(FinalPath, "")
                            ; [B5 对称] 空文件占位同样按配置设置只读（与 ApplyPatchBranch 的 B5 对齐）
                            if (SafeBool(SafeGet(Act, "readonly", false))) {
                                SetFileReadOnly(FinalPath, true)
                            }
                            FixedCount++
                        }
                    } else {
                        if (ActMd5 != "" && GetLocalTargetMd5Cached(FinalPath) == ActMd5) {
                            SkippedCount++
                            SetStatusBarText("文件 [" . Act["file_name"] . "] 已与官方版本一致，跳过替换。")
                            ; [D3] 已是官方版本但可能缺只读属性，按配置补设
                            if (SafeBool(SafeGet(Act, "readonly", false))) {
                                SetFileReadOnly(FinalPath, true)
                            }
                        } else {
                            LocalCacheFile := GetRepairCachePath(Act)
                            if FileExist(LocalCacheFile) {
                                if (FDir != "" && !DirExist(FDir)) {
                                    DirCreate(FDir)
                                }
                                ; [D2] 覆盖前清除目标只读（目标可能是被汉化设为只读的文件）
                                if (FileExist(FinalPath)) {
                                    ClearFileReadOnly(FinalPath)
                                }
                                FileCopy(LocalCacheFile, FinalPath, 1)
                                ; [D2] 按配置设置只读属性
                                if (SafeBool(SafeGet(Act, "readonly", false))) {
                                    SetFileReadOnly(FinalPath, true)
                                }
                                FixedCount++
                            } else {
                                throw Error("未找到本地缓存文件: " . Act["file_name"])
                            }
                        }
                    }
                } else if (ActType == "run") {
                    if FileExist(FinalPath) {
                        IsHide := Act.Has("hide") ? Act["hide"] : false
                        RunTargetProgram(FinalPath, IsHide)
                    }
                }
            } catch {
                FailedFiles.Push(RelPath)
            }
        }
        if (FailedFiles.Length > 0) {
            throw Error("部分文件修复替换失败，可能被其他进程占用。建议关闭游戏后重试。")
        }
        ; 重置当前安装路径的全部 Profile 汉化状态（即使全部文件跳过也必须执行）
        NormalizedInstallPath := PathUtil.Normalize(g_InstallPath)
        for KeyName, ConfigObj in g_ConfigCache.OwnProps() {
            if (SubStr(KeyName, 1, 8) == "Profile_" && Type(ConfigObj) == "Object") {
                if (ConfigObj.HasOwnProp("InstallPath") && ConfigObj.InstallPath != "") {
                    if (StrLower(PathUtil.Normalize(ConfigObj.InstallPath)) == StrLower(NormalizedInstallPath)) {
                        ConfigObj.IsPatched := 0
                        ConfigObj.LocalPatchVersion := ""
                        ConfigObj.LocalPatchBranchID := 0
                    }
                }
            }
        }
        SaveAllConfig()
        ; 清理当前安装路径的全部备份目录
        BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
        if DirExist(BackupBaseDir) {
            loop files, BackupBaseDir . "\*", "D" {
                TestManifest := A_LoopFileFullPath . "\backup_manifest.json"
                if FileExist(TestManifest) {
                    try {
                        Parsed := JSON.parse(FileRead(TestManifest, "UTF-8"))
                        if (Type(Parsed) == "Map" && Parsed.Has("install_path")) {
                            if (StrLower(PathUtil.Normalize(Parsed["install_path"])) == StrLower(NormalizedInstallPath)) {
                                ; [E2] 强制删除（递归清只读），避免只读备份残留
                                ForceDeleteDirectory(A_LoopFileFullPath)
                            }
                        }
                    }
                }
            }
        }
        SetStatusBarText()
        StatText := ""
        if (TotalCount > 0) {
            StatText := "`r`n`r`n共涉及 " . TotalCount . " 个语言文件：跳过 " . SkippedCount . " 个，重新写入 " . FixedCount . " 个。"
        }
        ShowMessageDialog("本地语言环境修复成功！`r`n`r`n已恢复至游戏默认语言。" . StatText)
    } catch Error as Err {
        SetStatusBarText()
        ShowMessageDialog("修复本地语言环境失败：`r`n`r`n" . Err.Message)
    }
}

; 修复缓存路径（与 GetLocalCachePath 对称：纯文件名防穿越 + Normalize）
GetRepairCachePath(Act) {
    global g_RepairCacheDir
    FileNameOnly := ""
    if (Type(Act) == "Map") {
        if (Act.Has("file_name")) {
            FileNameOnly := SafeString(Act["file_name"])
        } else if (Act.Has("filename")) {
            FileNameOnly := SafeString(Act["filename"])
        }
    } else {
        FileNameOnly := SafeString(Act)
    }
    FileNameOnly := LTrim(StrReplace(FileNameOnly, "/", "\"), "\")
    PureName := ""
    if (FileNameOnly != "") {
        SplitPath(FileNameOnly, &PureName)
    }
    if (PureName == "" || InStr(PureName, "..")) {
        return ""
    }
    return PathUtil.Normalize(A_ScriptDir . "\" . g_RepairCacheDir . "\" . PureName)
}

DownloadDirectFileAsync(DirectUrl, DestPath, FileAction) {
    global MainStatusBar
    TargetUrl := ResolveRemoteDownloadUrl(DirectUrl)
    TotalBytes := SafeNumber(FileAction["file_size"], 0)
    ParentDir := ""
    SplitPath(DestPath, , &ParentDir)
    if (ParentDir != "" && !DirExist(ParentDir)) {
        try {
            DirCreate(ParentDir)
        }
    }
    if FileExist(DestPath) {
        try {
            FileDelete(DestPath)
        } catch {
            return false
        }
    }
    isDone := false
    hasError := false
    OnFinishedCallback(result) {
        if (result is OSError || result is Error) {
            hasError := true
        }
        isDone := true
    }
    OnProgressCallback(downloaded, total) {
        if (total > 0 && TotalBytes <= 0) {
            TotalBytes := total
        }
        CurrentSizeStr := FormatFileSize(downloaded)
        TotalStr := (TotalBytes > 0) ? FormatFileSize(TotalBytes) : "未知大小"
        StatusText := Format("`t正在下载修复文件：{} [{} / {}]", FileAction["file_name"], CurrentSizeStr, TotalStr)
        SetStatusBarText()
        MainStatusBar.SetText(StatusText)
    }
    SetStatusBarText()
    MainStatusBar.SetText(Format("`t开始下载修复文件：{}", FileAction["file_name"]))
    try {
        req := DownloadAsync(TargetUrl, DestPath, OnFinishedCallback, OnProgressCallback)
    } catch {
        return false
    }
    MaxWaitMs := 600000
    StartWait := A_TickCount
    while (!isDone && A_TickCount - StartWait < MaxWaitMs) {
        Sleep(50)
    }
    if (!isDone) {
        hasError := true
    }
    if (hasError || !FileExist(DestPath) || FileGetSize(DestPath) == 0) {
        return false
    }
    return true
}

; 远程路径提取：新键 remote_file_name 优先，旧键 remote_filename 兜底。
ExtractActionRemoteFile(Act) {
    RemoteFile := SafeString(SafeGet(Act, "remote_file_name", ""))
    if (RemoteFile == "") {
        RemoteFile := SafeString(SafeGet(Act, "remote_filename", ""))
    }
    return RemoteFile
}

; 本地文件名提取：新键 file_name 优先，旧键 filename 兜底，
; 最后从远程路径截取文件名（防漏写 file_name 的手误）
ExtractActionFileName(Act, RemoteFile) {
    FileNameVal := SafeString(SafeGet(Act, "file_name", ""))
    if (FileNameVal == "") {
        FileNameVal := SafeString(SafeGet(Act, "filename", ""))
    }
    if (FileNameVal == "" && RemoteFile != "") {
        ExtractedName := ""
        SplitPath(RemoteFile, &ExtractedName)
        FileNameVal := ExtractedName
    }
    return FileNameVal
}

; ==============================================================================
; delta_patch_info 解析与守卫：
; 兼容单对象旧写法（包成数组）；四要素齐全 + 产物/基线/体积三重约束；
; 按 file_size 升序后按 (base_file_md5, file_md5) 双重去重，保留最小候选
; ==============================================================================
ParseDeltaPatchInfo(ActMd5, ActSize, RawDelta) {
    Result := []
    Entries := []
    if (Type(RawDelta) == "Map") {
        Entries.Push(RawDelta)
    } else if (Type(RawDelta) == "Array") {
        Entries := RawDelta
    } else {
        return Result
    }
    Collected := []
    for Raw in Entries {
        if (Type(Raw) != "Map") {
            continue
        }
        DName := SafeString(SafeGet(Raw, "file_name", ""))
        if (DName == "") {
            DName := SafeString(SafeGet(Raw, "filename", ""))
        }
        if (DName == "" || InStr(DName, "\") || InStr(DName, "/") || InStr(DName, "..")) {
            continue
        }
        DRemote := SafeString(SafeGet(Raw, "remote_file_name", ""))
        if (DRemote == "") {
            DRemote := SafeString(SafeGet(Raw, "remote_filename", ""))
        }
        if (DRemote == "") {
            continue
        }
        DIsUrl := InStr(DRemote, "://") ? true : false
        DClean := StrReplace(DRemote, "\", "/")
        if (!DIsUrl) {
            DClean := RegExReplace(DClean, "i)^https?://", "")
            DClean := LTrim(DClean, "/")
        }
        DMd5 := StrLower(SafeString(SafeGet(Raw, "file_md5", "")))
        DBase := StrLower(SafeString(SafeGet(Raw, "base_file_md5", "")))
        if (DBase == "") {
            DBase := StrLower(SafeString(SafeGet(Raw, "target_file_md5", "")))
        }
        DSize := SafeNumber(SafeGet(Raw, "file_size", 0), 0)
        if (DMd5 == "" || DBase == "" || DSize <= 0) {
            continue
        }
        if (ActMd5 != "" && DMd5 == ActMd5) {
            continue
        }
        if (ActMd5 != "" && DBase == ActMd5) {
            continue
        }
        if (ActSize > 0 && DSize >= ActSize) {
            continue
        }
        Collected.Push(Map("file_name", DName, "remote_file_name", DClean, "is_remote_url", DIsUrl, "file_md5", DMd5, "base_file_md5", DBase, "file_size", DSize))
    }
    SortActionDeltaArray(Collected)
    SeenBase := Map()
    SeenDelta := Map()
    for Cand in Collected {
        if (SeenBase.Has(Cand["base_file_md5"]) || SeenDelta.Has(Cand["file_md5"])) {
            continue
        }
        SeenBase[Cand["base_file_md5"]] := true
        SeenDelta[Cand["file_md5"]] := true
        Result.Push(Cand)
    }
    return Result
}

; 冒泡升序（候选数量极小，无需通用排序）
SortActionDeltaArray(Arr) {
    n := Arr.Length
    loop n - 1 {
        i := A_Index
        loop n - i {
            j := A_Index
            if (Arr[j]["file_size"] > Arr[j + 1]["file_size"]) {
                Tmp := Arr[j]
                Arr[j] := Arr[j + 1]
                Arr[j + 1] := Tmp
            }
        }
    }
}

; ==============================================================================
; 增量基线预检（FIX-A）：仅对配置了 delta_patch_info 的 replace 动作做基线校验，
; 目标文件 MD5 计入 g_DeltaTargetCheckCache 供后续链路复用（未覆盖的调用点现算回填）。
; 分类判定：文件不存在 / 已是当前产物 / 命中已知基线 → 正常（静默）；
; 无任何已知来源可解释 → 异常，返回异常数组（触发 MsgId 1006 知情选择）。
; 未配置增量的动作无论本机状态如何均走全量覆盖，不弹窗（消除官方原版文件误报）。
; ==============================================================================
PrecheckPatchBranch(ActionsArray) {
    global g_DeltaTargetCheckCache, g_CurrentServer, g_InstallPath
    g_DeltaTargetCheckCache := Map()
    Anomalies := []
    KnownMd5Map := CollectKnownBaselineMd5(ActionsArray)
    for Act in ActionsArray {
        if (Type(Act) != "Map") {
            continue
        }
        if (SafeString(SafeGet(Act, "type", "add")) != "replace") {
            continue
        }
        ; [FIX-A] 守卫：未配置增量候选的动作一律跳过基线校验
        DeltaCandidates := SafeGet(Act, "delta_patch_info", [])
        if (Type(DeltaCandidates) != "Array" || DeltaCandidates.Length == 0) {
            continue
        }
        TargetMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
        if (TargetMd5 == "" || TargetMd5 == "d41d8cd98f00b204e9800998ecf8427e") {
            continue
        }
        RelPath := SafeString(SafeGet(Act, "target_relative_path", ""))
        if (RelPath == "" || InStr(RelPath, "..")) {
            continue
        }
        TargetPath := ResolveTargetPath(RelPath)
        PathKey := StrLower(TargetPath)
        LocalMd5 := ""
        LocalSize := 0
        if FileExist(TargetPath) {
            LocalMd5 := HashFileMd5(TargetPath)
            try {
                LocalSize := FileGetSize(TargetPath)
            }
        }
        g_DeltaTargetCheckCache[PathKey] := {
            Md5: LocalMd5,
            Size: LocalSize
        }
        if (LocalMd5 == "") {
            continue
        }
        if (LocalMd5 == TargetMd5) {
            continue
        }
        if (KnownMd5Map.Has(PathKey) && KnownMd5Map[PathKey].Has(LocalMd5)) {
            continue
        }
        Anomalies.Push(Map("target_relative_path", RelPath, "target_path", TargetPath, "file_name", SafeString(SafeGet(Act, "file_name", "")), "file_size", SafeNumber(SafeGet(Act, "file_size", 0), 0), "local_md5", LocalMd5, "local_size", LocalSize, "expected_md5", TargetMd5))
    }
    return Anomalies
}

; ==============================================================================
; 已知合法基线集合：PathKey(小写目标绝对路径) → { md5 → true }
; 三个来源（与发布端基线策略一一对应）：
; 1. 当前分支各动作 delta_patch_info 的 base_file_md5（历史补丁产物）
; 2. repair_config replace 动作的 file_md5（官方原版）
; 3. rawBackup 备份清单中的补丁产物 MD5（上次汉化结果）
; ==============================================================================
CollectKnownBaselineMd5(ActionsArray) {
    global g_CurrentServer, g_InstallPath
    Known := Map()
    AddKnown(RelPath, Md5) {
        Clean := StrReplace(RelPath, "/", "\")
        Clean := LTrim(Clean, "\")
        if (Clean == "" || InStr(Clean, "..") || Md5 == "") {
            return
        }
        PathKey := StrLower(ResolveTargetPath(Clean))
        if (!Known.Has(PathKey)) {
            Known[PathKey] := Map()
        }
        Known[PathKey][Md5] := true
    }
    if (Type(ActionsArray) == "Array") {
        for Act in ActionsArray {
            if (Type(Act) != "Map") {
                continue
            }
            RelPath := SafeString(SafeGet(Act, "target_relative_path", ""))
            DeltaArr := SafeGet(Act, "delta_patch_info", [])
            if (Type(DeltaArr) != "Array") {
                continue
            }
            for Cand in DeltaArr {
                if (Type(Cand) != "Map") {
                    continue
                }
                AddKnown(RelPath, StrLower(SafeString(SafeGet(Cand, "base_file_md5", ""))))
            }
        }
    }
    if (Type(g_CurrentServer) == "Map" && g_CurrentServer.Has("repair_config")) {
        RCList := g_CurrentServer["repair_config"]
        if (Type(RCList) == "Array") {
            for RCItem in RCList {
                if (Type(RCItem) != "Map" || !RCItem.Has("actions") || Type(RCItem["actions"]) != "Array") {
                    continue
                }
                for Act in RCItem["actions"] {
                    if (Type(Act) != "Map") {
                        continue
                    }
                    if (SafeString(SafeGet(Act, "type", "add")) != "replace") {
                        continue
                    }
                    AddKnown(SafeString(SafeGet(Act, "target_relative_path", "")), StrLower(SafeString(SafeGet(Act, "file_md5", ""))))
                }
            }
        }
    }
    BackupBaseDir := PathUtil.Normalize(A_ScriptDir . "\rawBackup")
    NormalizedInstallPath := PathUtil.Normalize(g_InstallPath)
    if DirExist(BackupBaseDir) {
        loop files, BackupBaseDir . "\*", "D" {
            TestManifest := A_LoopFileFullPath . "\backup_manifest.json"
            if !FileExist(TestManifest) {
                continue
            }
            try {
                Parsed := JSON.parse(FileRead(TestManifest, "UTF-8"))
                if (Type(Parsed) != "Map" || !Parsed.Has("install_path")) {
                    continue
                }
                if (StrLower(PathUtil.Normalize(Parsed["install_path"])) != StrLower(NormalizedInstallPath)) {
                    continue
                }
                BackupActions := Parsed.Has("actions") ? Parsed["actions"] : []
                if (Type(BackupActions) != "Array") {
                    continue
                }
                for Act in BackupActions {
                    if (Type(Act) != "Map") {
                        continue
                    }
                    if (SafeString(SafeGet(Act, "type", "add")) != "replace") {
                        continue
                    }
                    AddKnown(SafeString(SafeGet(Act, "target_relative_path", "")), StrLower(SafeString(SafeGet(Act, "file_md5", ""))))
                }
            }
        }
    }
    return Known
}

; 目标文件 MD5 缓存读取（预检阶段已哈希的直接复用，未命中现算并回填）
GetLocalTargetMd5Cached(TargetPath) {
    global g_DeltaTargetCheckCache
    PathKey := StrLower(TargetPath)
    if (g_DeltaTargetCheckCache.Has(PathKey)) {
        return g_DeltaTargetCheckCache[PathKey].Md5
    }
    if (!FileExist(TargetPath)) {
        return ""
    }
    LocalMd5 := HashFileMd5(TargetPath)
    LocalSize := 0
    try {
        LocalSize := FileGetSize(TargetPath)
    }
    g_DeltaTargetCheckCache[PathKey] := {
        Md5: LocalMd5,
        Size: LocalSize
    }
    return LocalMd5
}

; 过滤当前动作下基线匹配本机文件的增量候选（配置解析阶段已按 file_size 升序）
FindDeltaCandidates(Act, LocalMd5) {
    Result := []
    DeltaArr := SafeGet(Act, "delta_patch_info", [])
    if (Type(DeltaArr) != "Array") {
        return Result
    }
    for Cand in DeltaArr {
        if (Type(Cand) != "Map") {
            continue
        }
        if (SafeString(SafeGet(Cand, "base_file_md5", "")) == LocalMd5) {
            Result.Push(Cand)
        }
    }
    return Result
}

; ==============================================================================
; 单个 replace 动作的增量优先尝试：
; 本地基线 MD5 → 匹配候选（最小优先）→ 下载 delta → 验包 → AHKDLT01 应用 →
; 产物 MD5 必须精确等于动作 file_md5 → 产物等同全量包，交给既有替换链路。
; 任何一步失败静默返回 false，由调用方回退全量下载，不打扰用户。
; ==============================================================================
TryApplyDeltaForAction(Act, KeyName, TempDownloadList, DeltaTempFiles) {
    TargetPath := ResolveTargetPath(SafeGet(Act, "target_relative_path", ""))
    LocalMd5 := GetLocalTargetMd5Cached(TargetPath)
    if (LocalMd5 == "") {
        return false
    }
    for Cand in FindDeltaCandidates(Act, LocalMd5) {
        if (TrySingleDeltaForAction(Act, KeyName, Cand, TempDownloadList, DeltaTempFiles)) {
            return true
        }
    }
    return false
}

TrySingleDeltaForAction(Act, KeyName, Cand, TempDownloadList, DeltaTempFiles) {
    global MainStatusBar
    TargetPath := ResolveTargetPath(SafeGet(Act, "target_relative_path", ""))
    RandomSuffix := A_TickCount . "_" . Random(1000, 9999)
    ; ── 1. delta 缓存：与其他补丁文件同目录（patches\{md5}.dlt），MD5 命中免下载 ──
    DeltaUseTemp := false
    DeltaCacheFile := GetLocalCachePath(Cand)
    if (DeltaCacheFile == "") {
        DeltaCacheFile := PathUtil.Normalize(A_Temp . "\dltcache_" . RandomSuffix . ".tmp")
        DeltaUseTemp := true
    }
    HaveDelta := false
    if FileExist(DeltaCacheFile) {
        try {
            HaveDelta := (HashFileMd5(DeltaCacheFile) == Cand["file_md5"])
        }
    }
    if (!HaveDelta) {
        TmpFile := PathUtil.Normalize(A_Temp . "\" . SafeString(Cand["file_name"]) . "_" . RandomSuffix . ".tmp")
        if FileExist(TmpFile) {
            FileDelete(TmpFile)
        }
        ; ── delta 缓存未命中才触网：惰性测速（会话内复用）；失败静默回退全量 ──
        DeltaDownloaded := false
        try {
            EnsureMirrorReady()
            DeltaDownloaded := DownloadPatchFileAsync(Cand["remote_file_name"], TmpFile, Cand)
        } catch {
            DeltaDownloaded := false
        }
        if (!DeltaDownloaded) {
            if FileExist(TmpFile) {
                FileDelete(TmpFile)
            }
            return false
        }
        if (HashFileMd5(TmpFile) != Cand["file_md5"]) {
            if FileExist(TmpFile) {
                FileDelete(TmpFile)
            }
            return false
        }
        if (DeltaUseTemp) {
            DeltaTempFiles.Push(TmpFile)
        } else {
            Moved := false
            try {
                FileMove(TmpFile, DeltaCacheFile, 1)
                Moved := FileExist(DeltaCacheFile)
            }
            if (!Moved) {
                DeltaTempFiles.Push(TmpFile)   ; 登记后成功/失败路径都会被统一清理
                DeltaCacheFile := TmpFile
            }
        }
    }
    ; ── 2. 应用增量：本地基线 + delta → 临时产物（与客户端同一引擎）──
    MainStatusBar.SetText("`t正在应用增量补丁： " . SafeString(Act["file_name"]))
    OutTmp := PathUtil.Normalize(A_Temp . "\dltout_" . RandomSuffix . ".tmp")
    ApplyOk := false
    try {
        ApplyOk := DeltaApplyToFile(TargetPath, DeltaCacheFile, OutTmp)
    }
    if (DeltaUseTemp) {
        try {
            if FileExist(DeltaCacheFile) {
                FileDelete(DeltaCacheFile)
            }
        }
    }
    if (!ApplyOk) {
        if FileExist(OutTmp) {
            FileDelete(OutTmp)
        }
        return false
    }
    ; ── 3. 产物校验：与全量下载同一 MD5 锚点 ──
    if (HashFileMd5(OutTmp) != Act["file_md5"]) {
        if FileExist(OutTmp) {
            FileDelete(OutTmp)
        }
        return false
    }
    ; ── 4. 产物持久化：落到与其他补丁相同的缓存位，撤销后重打时零下载 ──
    LocalCacheFile := GetLocalCachePath(Act)
    SrcFile := OutTmp
    if (LocalCacheFile != "") {
        try {
            FileMove(OutTmp, LocalCacheFile, 1)
            SrcFile := LocalCacheFile
        } catch {
            SrcFile := OutTmp
            DeltaTempFiles.Push(OutTmp)
        }
    } else {
        DeltaTempFiles.Push(OutTmp)
    }
    TempDownloadList[KeyName] := Map("src", SrcFile, "fileAction", Act)
    return true
}

; 增量产物临时文件清理（成功与失败路径都要调用）
CleanupDeltaTempFiles(Files) {
    if (Type(Files) != "Array") {
        return
    }
    for FilePath in Files {
        try {
            if FileExist(FilePath) {
                FileDelete(FilePath)
            }
        }
    }
}

; ==============================================================================
; 增量基线不匹配弹窗（两按钮约定：主操作居左且 Default）：
; 全量替换 → 用户知情同意硬覆盖，直接进入 ApplyPatchBranch（跳过覆盖确认）
; ==============================================================================
ShowDeltaMismatchDialog(Anomalies, ContextMap) {
    global g_DialogCallbacks, MainGui, g_IsPatching
    MsgId := 1006
    MismatchGui := Gui("+Owner" . MainGui.Hwnd, "增量更新提示")
    MismatchGui.SetFont("s9", "Microsoft YaHei UI")
    MismatchGui.Add("Text", "x15 y15 w490 h25", "以下补丁目标文件与已知增量基线不匹配，增量更新不可用。").SetFont("s10 bold")
    LV := MismatchGui.Add("ListView", "x15 y45 w490 h110 -Multi", [
        "文件",
        "大小",
        "本地 MD5"
    ])
    LV_ApplyExplorerTheme(LV)
    for Item in Anomalies {
        LvSize := (Item["local_size"] > 0) ? FormatFileSize(Item["local_size"]) : "缺失"
        LvMd5 := (Item["local_md5"] != "") ? Item["local_md5"] : "-"
        LV.Add("", SafeString(Item["file_name"]), LvSize, LvMd5)
    }
    LV_AutoSizeAll(LV)
    HintText := "可能原因：游戏已更新到新版本，或文件被其他工具修改、损坏。"
        . "`r`n全量替换将直接覆盖上述文件；若怀疑游戏已更新，建议先取消，"
        . "`r`n通过 Steam - 验证游戏文件的完整性 / PURPLE - 检查文件 后再执行汉化。"
    MismatchGui.Add("Text", "x15 y165 w490 h52", HintText)
    BtnCancel := MismatchGui.Add("Button", "x422 y232 w84 h30", "取消")
    BtnConfirm := MismatchGui.Add("Button", "x309 y232 w100 h30 Default", "全量替换")
    CloseDialog(UserChoice) {
        if (!UserChoice) {
            g_IsPatching := false
        }
        MainGui.Opt("-Disabled")
        try {
            WinActivate("ahk_id " MainGui.Hwnd)
        }
        MismatchGui.Destroy()
        RefreshUi()
        if (UserChoice) {
            HandleDeltaMismatchConfirmed(ContextMap)
        }
    }
    g_DialogCallbacks[MsgId] := CloseDialog
    BtnConfirm.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 1, , MainGui.Hwnd))
    BtnCancel.OnEvent("Click", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    MismatchGui.OnEvent("Close", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    MismatchGui.OnEvent("Escape", (*) => PostMessage(0x0900, MsgId, 0, , MainGui.Hwnd))
    MismatchGui.Show("w520 h275")
    BtnConfirm.Focus()
    MainGui.Opt("+Disabled")
}

HandleDeltaMismatchConfirmed(ContextMap) {
    ApplyPatchBranch(ContextMap["branch"], ContextMap["actions"], ContextMap["branchId"], ContextMap["isUpdate"])
}

; ==============================================================================
; 分支体积统计：
; FullSize — 全量大小 = Σ add/replace 动作 file_size（排除空文件占位动作）
; DeltaMin / DeltaMax — 走增量路径的预计下载量上下限
; ==============================================================================
GetBranchSizeInfo(PatchBranch) {
    EmptyMd5 := "d41d8cd98f00b204e9800998ecf8427e"
    FullSize := 0
    DeltaMin := 0
    DeltaMax := 0
    HasDelta := false
    if (Type(PatchBranch) != "Map" || !PatchBranch.Has("actions") || Type(PatchBranch["actions"]) != "Array") {
        return {
            FullSize: 0,
            DeltaMin: 0,
            DeltaMax: 0,
            HasDelta: false
        }
    }
    for Act in PatchBranch["actions"] {
        if (Type(Act) != "Map") {
            continue
        }
        ActType := SafeString(SafeGet(Act, "type", "add"))
        if (ActType != "add" && ActType != "replace") {
            continue
        }
        ActSize := SafeNumber(SafeGet(Act, "file_size", 0), 0)
        ActMd5 := StrLower(SafeString(SafeGet(Act, "file_md5", "")))
        if (ActMd5 == EmptyMd5 || ActSize <= 0) {
            continue
        }
        FullSize += ActSize
        BaseBest := Map()
        DeltaArr := SafeGet(Act, "delta_patch_info", [])
        if (Type(DeltaArr) == "Array") {
            for Cand in DeltaArr {
                if (Type(Cand) != "Map") {
                    continue
                }
                CSize := SafeNumber(SafeGet(Cand, "file_size", 0), 0)
                CBase := StrLower(SafeString(SafeGet(Cand, "base_file_md5", "")))
                CMd5 := StrLower(SafeString(SafeGet(Cand, "file_md5", "")))
                if (CSize <= 0 || CBase == "" || CMd5 == "" || CMd5 == ActMd5 || CBase == ActMd5) {
                    continue
                }
                if (!BaseBest.Has(CBase) || CSize < BaseBest[CBase]) {
                    BaseBest[CBase] := CSize
                }
            }
        }
        if (BaseBest.Count > 0) {
            ActMin := 0
            ActMax := 0
            First := true
            for CBase, CSize in BaseBest {
                if (First) {
                    ActMin := CSize
                    ActMax := CSize
                    First := false
                } else {
                    if (CSize < ActMin) {
                        ActMin := CSize
                    }
                    if (CSize > ActMax) {
                        ActMax := CSize
                    }
                }
            }
            DeltaMin += ActMin
            DeltaMax += ActMax
            HasDelta := true
        } else {
            ; 该动作无可用增量 → 增量路径下此文件仍走全量
            DeltaMin += ActSize
            DeltaMax += ActSize
        }
    }
    return {
        FullSize: FullSize,
        DeltaMin: DeltaMin,
        DeltaMax: DeltaMax,
        HasDelta: HasDelta
    }
}

; 选择界面体积文案：
; 无增量 → "全量 38.1 MB"；增量单一尺寸 → "增量 3.96 MB / 全量 38.1 MB"；
; 增量多尺寸 → "增量 3.96 ~ 4.05 MB / 全量 38.1 MB"
GetBranchSizeDisplayText(PatchBranch) {
    Info := GetBranchSizeInfo(PatchBranch)
    FullText := FormatFileSize(Info.FullSize)
    if (!Info.HasDelta) {
        return "全量 " . FullText
    }
    if (Info.DeltaMin == Info.DeltaMax) {
        return "增量 " . FormatFileSize(Info.DeltaMin) . " / 全量 " . FullText
    }
    return "增量 " . FormatFileSize(Info.DeltaMin) . " ~ " . FormatFileSize(Info.DeltaMax) . " / 全量 " . FullText
}

; LV 全列自适应：按行内容 + 表头取宽，数据行 Add 完成后调用
LV_AutoSizeAll(LV) {
    Loop LV.GetCount("Col") {
        LV.ModifyCol(A_Index, "AutoHdr")
    }
}

; changelog 压成 ListView 单行文本：去换行、压空白、截断。
ChangeLogToListText(Text) {
    Text := StrReplace(Text, "`r`n", " ")
    Text := StrReplace(Text, "`n", " ")
    Text := StrReplace(Text, "`r", " ")
    Text := RegExReplace(Text, "\s+", " ")
    Text := Trim(Text)
    if (StrLen(Text) > 50) {
        Text := SubStr(Text, 1, 50) . "…"
    }
    return (Text = "") ? "-" : Text
}