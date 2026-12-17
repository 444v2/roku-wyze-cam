' MainScene - Wyze camera grid with live fullscreen.
'
' The Roku has a single hardware video decoder, so only one live video
' can play at a time. The grid therefore shows JPEG snapshots from
' go2rtc (refreshed on a timer), and OK opens the selected camera
' as a live fullscreen video on the one Video node.
'
' The Roku screensaver only stays off while a Video node with
' disableScreenSaver is playing, so the selected camera's stream
' keeps playing in a tiny muted 2x2 tile in the corner while the
' grid is showing. That holds off the screensaver and keeps the
' stream warm, so fullscreen is instant.
'
' Camera names, stream names and HLS URLs come from pkg:/config.json.
' The snapshot refresh interval (default 15 seconds) is adjustable
' from the settings screen (press *) and saved in the registry.

sub init()
    print "INIT: start"
    m.statusLabel = m.top.findNode("statusLabel")
    m.titleLabel = m.top.findNode("titleLabel")
    m.highlightRect = m.top.findNode("highlightRect")
    m.hintLabel = m.top.findNode("hintLabel")
    m.playerBar = m.top.findNode("playerBar")
    m.playerLabel = m.top.findNode("playerLabel")
    m.video = m.top.findNode("videoPlayer")
    m.refreshTimer = m.top.findNode("refreshTimer")
    m.settingsGroup = m.top.findNode("settingsGroup")
    m.settingsValueLabel = m.top.findNode("settingsValue")
    m.posters = [m.top.findNode("poster0"), m.top.findNode("poster1")]
    m.labels = [m.top.findNode("label0"), m.top.findNode("label1")]

    ' Tile geometry for the grid (two 16:9 tiles side by side).
    m.tileX = [0, 640]
    m.tileY = 120

    m.playing = false ' true when one camera is fullscreen
    m.settingsOpen = false
    m.currentIndex = 0
    m.selectedIndex = 0
    m.videoIndex = -1 ' which camera the Video node is playing
    m.cameras = []
    m.snapCounter = 0
    m.loadError = ""
    m.go2rtcBase = ""
    m.refreshInterval = 15
    m.settingsValue = 15

    loadSettings()
    loadConfig()
    print "INIT: config loaded"

    if m.cameras.count() = 0
        if m.loadError <> ""
            setStatus(m.loadError)
        else
            setStatus("No cameras in config.json. Edit config.json with your wyze-bridge HLS URLs, then reinstall.")
        end if
        print "INIT: no cameras"
        return
    end if

    ' Derive the go2rtc base URL from the first camera's HLS URL.
    url = m.cameras[0].url
    apiPos = Instr(1, url, "/api/")
    if apiPos > 0
        m.go2rtcBase = Left(url, apiPos - 1)
    else
        m.go2rtcBase = "http://192.168.1.100:1984"
    end if

    for i = 0 to 1
        if i < m.cameras.count()
            m.labels[i].text = m.cameras[i].name
        else
            m.posters[i].visible = false
            m.labels[i].text = ""
        end if
    end for

    m.video.observeField("state", "onVideoState")
    m.refreshTimer.observeField("fire", "onRefreshFire")
    m.refreshTimer.duration = m.refreshInterval

    refreshSnapshots()
    m.refreshTimer.control = "start"

    ' Start the selected camera playing in the tiny background tile.
    ' This holds off the screensaver and warms the stream.
    setVideoContent(0, true)
    setVideoGrid()

    updateSelection()
    setStatus("Cameras loaded.")
    m.top.setFocus(true)
    print "INIT: done"
end sub

' Write to the status line when the label exists.
sub setStatus(text as string)
    if m.statusLabel <> invalid
        m.statusLabel.text = text
    end if
end sub

' Read pkg:/config.json. Expected shape:
' { "cameras": [ { "name": "Garage Cam",
'                "url": "http://192.168.1.100:1984/api/stream.m3u8?src=garage_cam",
'                "stream": "garage_cam" } ] }
' Sets m.loadError when the file cannot be used, so the screen says why.
sub loadConfig()
    text = ReadAsciiFile("pkg:/config.json")
    if text = invalid or text = ""
        m.loadError = "config.json not found or empty."
        return
    end if
    parsed = ParseJson(text)
    if parsed = invalid
        m.loadError = "config.json did not parse as JSON."
        return
    end if
    if parsed.cameras = invalid
        m.loadError = "config.json has no cameras list."
        return
    end if
    m.cameras = parsed.cameras
end sub

' Load the refresh interval from the registry (default 15 seconds).
sub loadSettings()
    m.refreshInterval = 15
    reg = CreateObject("roRegistry")
    if reg = invalid
        return
    end if
    sec = CreateObject("roRegistrySection", "WyzeCams")
    if sec = invalid
        return
    end if
    val = sec.Read("refreshInterval")
    if val <> invalid and val <> ""
        m.refreshInterval = val.toInt()
        if m.refreshInterval < 5
            m.refreshInterval = 5
        end if
        if m.refreshInterval > 60
            m.refreshInterval = 60
        end if
    end if
    m.settingsValue = m.refreshInterval
end sub

' Save the refresh interval to the registry.
sub saveSettings()
    reg = CreateObject("roRegistry")
    if reg = invalid
        return
    end if
    sec = CreateObject("roRegistrySection", "WyzeCams")
    if sec = invalid
        return
    end if
    sec.Write("refreshInterval", m.refreshInterval.toStr())
    sec.Flush()
end sub

' Build a snapshot URL for a camera. The x counter busts the Poster cache.
function snapshotUrl(index as integer) as string
    return m.go2rtcBase + "/api/frame.jpeg?src=" + m.cameras[index].stream + "&w=640&h=360&x=" + m.snapCounter.toStr()
end function

' Reload both grid tiles with fresh snapshots.
sub refreshSnapshots()
    m.snapCounter = m.snapCounter + 1
    for i = 0 to 1
        if i < m.cameras.count()
            m.posters[i].uri = snapshotUrl(i)
        end if
    end for
end sub

sub onRefreshFire(event)
    refreshSnapshots()
    ' Keep the background video alive; it holds off the screensaver.
    if not m.playing and m.video.state = "error"
        setVideoContent(m.selectedIndex, true)
    end if
end sub

' Move the highlight border to the selected tile and dim the other label.
sub updateSelection()
    m.highlightRect.translation = [m.tileX[m.selectedIndex] - 4, m.tileY - 4]
    for i = 0 to 1
        if i < m.cameras.count()
            if i = m.selectedIndex
                m.labels[i].color = "0xFFFFFFFF"
            else
                m.labels[i].color = "0xAAAAAAFF"
            end if
        end if
    end for
end sub

' Point the Video node at a camera's HLS stream and play it.
' Skips the work if it is already playing that camera, unless forced.
sub setVideoContent(index as integer, force as boolean)
    if index = m.videoIndex and not force
        return
    end if
    m.videoIndex = index
    cam = m.cameras[index]
    content = CreateObject("roSGNode", "ContentNode")
    content.url = cam.url
    content.streamFormat = "hls"
    content.title = cam.name
    content.live = true
    m.video.content = content
    m.video.enableTrickPlay = false
    m.video.control = "play"
end sub

' Shrink the Video node to a muted 2x2 tile in the corner. It keeps
' playing, which holds off the screensaver and keeps the stream warm.
sub setVideoGrid()
    m.video.width = 2
    m.video.height = 2
    m.video.translation = [1278, 718]
    m.video.mute = true
    m.video.visible = true
end sub

' Expand the Video node to fullscreen with sound.
sub setVideoFullscreen()
    m.video.width = 1280
    m.video.height = 720
    m.video.translation = [0, 0]
    m.video.mute = false
    m.video.visible = true
end sub

' Expand one camera to live fullscreen. The stream is usually already
' playing in the background tile, so this is instant.
sub goFullscreen(index)
    if index < 0 or index >= m.cameras.count()
        return
    end if
    m.currentIndex = index
    m.selectedIndex = index
    m.playing = true

    m.refreshTimer.control = "stop"

    m.posters[0].visible = false
    m.posters[1].visible = false
    m.labels[0].visible = false
    m.labels[1].visible = false
    m.titleLabel.visible = false
    m.highlightRect.visible = false
    m.hintLabel.visible = false
    m.statusLabel.visible = false

    m.playerBar.visible = true
    m.playerLabel.visible = true
    m.playerLabel.text = m.cameras[index].name + "  -  Live"
    setVideoContent(index, false)
    setVideoFullscreen()
    m.top.setFocus(true)
end sub

' Back to the snapshot grid. The video shrinks to the background tile
' and keeps playing, so the screensaver stays off.
sub goSplitView()
    m.playing = false
    m.playerBar.visible = false
    m.playerLabel.visible = false

    m.titleLabel.visible = true
    m.highlightRect.visible = true
    m.hintLabel.visible = true
    m.statusLabel.visible = true
    m.statusLabel.text = ""
    for i = 0 to 1
        if i < m.cameras.count()
            m.posters[i].visible = true
            m.labels[i].visible = true
        end if
    end for
    m.selectedIndex = m.currentIndex
    updateSelection()
    setVideoGrid()
    refreshSnapshots()
    m.refreshTimer.control = "start"
    m.top.setFocus(true)
end sub

' Open the settings overlay, starting from the current interval.
sub openSettings()
    m.settingsOpen = true
    m.settingsValue = m.refreshInterval
    updateSettingsLabel()
    m.settingsGroup.visible = true
    m.top.setFocus(true)
end sub

' Close the settings overlay. When save is true, apply and persist
' the new interval and restart the timer on it.
sub closeSettings(save as boolean)
    m.settingsOpen = false
    m.settingsGroup.visible = false
    if save
        m.refreshInterval = m.settingsValue
        saveSettings()
        m.refreshTimer.duration = m.refreshInterval
        m.refreshTimer.control = "stop"
        m.refreshTimer.control = "start"
        setStatus("Refresh interval set to " + m.refreshInterval.toStr() + " seconds.")
    end if
    m.top.setFocus(true)
end sub

' Change the interval being edited, clamped to 5 to 60 seconds.
sub adjustSettings(delta as integer)
    m.settingsValue = m.settingsValue + delta
    if m.settingsValue < 5
        m.settingsValue = 5
    end if
    if m.settingsValue > 60
        m.settingsValue = 60
    end if
    updateSettingsLabel()
end sub

sub updateSettingsLabel()
    m.settingsValueLabel.text = "Snapshot refresh: " + m.settingsValue.toStr() + " seconds"
end sub

sub onVideoState(event)
    state = event.getData()
    if state = "error"
        if m.playing
            m.playerLabel.text = m.cameras[m.currentIndex].name + "  -  Stream failed. Press OK to retry, Back for the grid."
        else
            m.labels[m.videoIndex].text = m.cameras[m.videoIndex].name + "  -  Stream failed"
        end if
    else if state = "playing"
        if m.playing
            m.playerLabel.text = m.cameras[m.currentIndex].name + "  -  Live"
        else
            m.labels[m.videoIndex].text = m.cameras[m.videoIndex].name
        end if
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press
        return false
    end if

    if m.settingsOpen
        if key = "back"
            closeSettings(false)
            return true
        else if key = "left"
            adjustSettings(-5)
            return true
        else if key = "right"
            adjustSettings(5)
            return true
        else if key = "OK"
            closeSettings(true)
            return true
        end if
        return false
    end if

    if m.playing
        if key = "back"
            goSplitView()
            return true
        else if key = "up" or key = "down" or key = "left" or key = "right"
            goFullscreen(1 - m.currentIndex)
            return true
        else if key = "OK"
            ' Retry the current stream.
            setVideoContent(m.currentIndex, true)
            return true
        end if
    else if m.cameras.count() > 0
        if key = "options"
            openSettings()
            return true
        else if key = "left" or key = "right" or key = "up" or key = "down"
            m.selectedIndex = 1 - m.selectedIndex
            if m.selectedIndex >= m.cameras.count()
                m.selectedIndex = 0
            end if
            updateSelection()
            ' Warm up the newly selected camera in the background tile.
            setVideoContent(m.selectedIndex, false)
            return true
        else if key = "OK"
            goFullscreen(m.selectedIndex)
            return true
        end if
    end if

    return false
end function
