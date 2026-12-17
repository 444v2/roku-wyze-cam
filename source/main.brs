' Wyze Cams for Roku - entry point
' Creates the SceneGraph screen and shows MainScene.

sub main()
    print "MAIN: start"
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    print "MAIN: screen created"
    scene = screen.CreateScene("MainScene")
    if scene = invalid
        print "MAIN: scene is INVALID"
    else
        print "MAIN: scene created ok"
    end if
    screen.show()
    print "MAIN: screen shown"

    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent"
            if msg.isScreenClosed() then return
        end if
    end while
end sub
