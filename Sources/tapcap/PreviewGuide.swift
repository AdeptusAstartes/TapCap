//
//  PreviewGuide.swift
//  TapCap
//
//  Created on 12/23/26.
//

/// How an AI agent makes a video for someone, or changes the flow or test they have for it: what to ask, what to write,
/// and what to check. The MCP server's `preview_guide` and `tapcap guide` both give it, so every agent gets the same one, and it
/// always matches this version of TapCap. Agents read all of it each time, so keep it short.
enum PreviewGuide {
    static let text = """
    # Making a video of someone's app with TapCap

    The person wants a video, like an App Store preview, and has no flow or test that shows what they want. You write \
    one, record it with TapCap, and adjust it with them. It's a conversation. They decide what to show; you do the work.

    **Keep them up to date in the chat, not only in your reasoning, which they may never see.** Write a sentence before you \
    write or change the flow or test, before each recording, and after each take, with how it turned out. If you're \
    trying again, say what was wrong and what you're changing. Leave out routine steps, like checking progress.

    **If they already have a flow or test and want it changed, don't start over.** Read it, record it if there's no take \
    yet, and agree on what to change. Then use sections 4 to 7.

    Tools are named as in TapCap's MCP server. On the command line: list_devices is `xcrun simctl list devices booted`, \
    check_maestro is `maestro --version`, list_tests is `tapcap tests` (Xcode and Android projects only), record_take \
    is `tapcap take`, change_style is `tapcap style`, render_take is `tapcap overlay`, \
    delete_takes is `tapcap delete`, and finger_script_guide is `tapcap guide finger-scripts`.

    ## 1. Get to know the app
    You need to read and write in the app's project folder. If you can't, ask the person to connect it. Without it, stop.

    Start with what you already know, then the README and the App Store description. Look for flows and tests they \
    already have, with list_tests: one may show how to reach a screen. Don't read the whole project.

    **Look at the app before you suggest anything,** if you can see and tap the simulator or emulator. First ask the \
    person which tool to use. If you have a tool that asks questions with choices to pick from, use it. Offer only the \
    tools you have that work on that device, such as Xcode's MCP server for iOS or adb for Android, and always put \
    computer use last. Ask once, then keep to their choice.

    If you can't open that tool's screenshots, ask for access to the folder they're in, even if the person gave it in another \
    chat: each chat needs its own. If you still can't, ask the person whether to use the next tool, computer use included.

    The code doesn't show you what looks good, how long things take to load, or what's in the way. Leave the app as you \
    found it, and end that tool's session, if it has one, before you record. Planning from \
    the code alone is the last resort: only if there's no way to see the app, or the person says to.

    ## 2. Talk it over
    In one short message, with only what they need to decide. Leave out bugs and anything else you noticed in the code. \
    If you have a tool that asks questions with choices to pick from, use it for every decision here and later, with \
    what you recommend first.

    - Say what you'd feature, as a guess they can correct. Ask only what you still need to know, such as what people \
    like most about the app, or what shouldn't be shown.
    - Always ask: a Maestro flow or a UI test? Strongly recommend Maestro. It's one new file, needs no build to \
    change, and leaves their project alone. The app has to be installed on the simulator. A \
    UI test needs a UI test target, and adding one changes their Xcode project.
    - Ask them to have a simulator running, with the app ready to film: signed in, past any permission alerts, and \
    with content that looks good.

    Use check_maestro to see if Maestro is installed. **If it isn't, still recommend it, and offer to install it for \
    them.** Let them choose: you install it, they install it themselves, or a UI test instead. If they want you to:
    1. Check that they have Java 17 or later, with `java -version`. Maestro needs it.
    2. Run `curl -fsSL "https://get.maestro.mobile.dev" | bash`. If you can't run commands on their Mac, give them this to \
    paste into Terminal. Don't use `brew install maestro`: that's a different app.
    3. Call check_maestro again.

    If something goes wrong, the steps are at https://docs.maestro.dev/maestro-cli/how-to-install-maestro-cli.

    ## 3. Agree on a plan
    A few plain sentences, not a table: what the video shows, in order, about how long it is, and where you'll save the \
    flow. Wait for a yes before you write anything.

    - **A Maestro flow** goes with their other flows, or in a new `.maestro` folder in the project if there are none.
    - **A UI test** goes in a new file in the UI test target's folder. If there's no such target, ask before adding one, \
    and offer Maestro instead. If list_tests doesn't show the new test, it isn't in the target yet.
    - Never replace a file. Change a flow or test they already have only if they ask you to. Otherwise, copy it.

    ## 4. Write one journey
    One flow, or one test, from start to finish. TapCap doesn't join or trim videos. Read the code for just the \
    screens in the plan, to find what to tap.

    - **An App Store preview is 15 to 30 seconds long: about 4 to 7 touches.** Maestro adds 1 to 2 seconds between \
    steps by itself. If it's too long, take steps out, or make the slow taps faster (see below).
    - Show the best thing first, and end on a good screen: it stays up for about 3 seconds.
    - Start with launchApp. TapCap leaves the app opening out of the video. Don't use clearState \
    unless they agree: it erases sign-ins and content, and can bring back permission alerts.
    - Find things by ID if they have one. Text can change with the content or the language.
    - Scroll slowly: 500 to 600 ms for a list.
    - **On an iOS simulator, a Maestro flow can also move the finger itself, from a script.** Use it when a tap takes too \
    long, a scroll has to stop in an exact place, or you need a pinch, which Maestro can't do. Read finger_script_guide \
    before you write one. Don't use it for steps that already work well.
    - Pause on a new screen, but not after every step. Maestro has no plain wait, so look for text that's never there:

    ```yaml
    - extendedWaitUntil:
        visible: "text that is never there"
        timeout: 1500
        optional: true
    ```

    - If the flow changes something in the app, like a setting or a favorite, change it back at the end, or it won't \
    run the same way twice.
    - Never change the app itself without asking first: not its code, its resources, or its project settings. That \
    includes small things, like adding an ID so the flow can find a button.

    ## 5. Pick a look
    If the project already has a TapCap project file, keep its style. Otherwise pick a preset and color that suit the app, with \
    change_style, and say why in a sentence. Ring is right for most apps. The color has to stand out from what's under \
    the touches, so the app's own main color is often a bad choice. Use fire and distortion effects only if they ask.

    For an App Store preview, also set outputs to appStorePreview, and statusBar to true for a clean 9:41 status bar. \
    Set these before recording, by giving change_style the flow. For a UI test, record once first: that makes the project file.

    ## 6. Record and check
    Try the flow by recording it with TapCap. Running Maestro yourself leaves its driver on the simulator, which stops \
    the next take. If you did that, you can use stopRunningDriver. If it's someone else's, ask first.

    Check the answer before any pictures: it passed, the touches are as many as you wrote, and the length is right. \
    Then look at a few frames, once, with get_frames:
    - Is every touch easy to see? This is the most common problem. Change the color, or tap somewhere plainer.
    - Is anything loading, empty, or in the way, like an alert or a keyboard?
    - Is there anything private, like a real name or email address?
    - Is there a long stretch where nothing happens?

    If you know what's wrong, say so in the chat, then fix it and record again. If you'd be guessing, or it's a matter of taste, show them and ask.

    ## 7. Show it
    The take is open in TapCap, ready to play, so point them there, and say which one it is by its time. On the command \
    line, it isn't: open its folder in the Finder instead. Give just one link, to the finished video: for an App Store \
    preview, the one listed as App Store Preview. The link's text is just the file's name. Suggest one or two \
    specific things they might change. A different journey or pace needs a new take. A new look doesn't.

    **For a new look, don't render each change.** Recording already rendered the take once. Call change_style: TapCap \
    switches to its Preview and shows the take in the new style right away. Ask them to press play there. Change it as many times as they like. Only when they say they're happy with it, call render_take, once, to put it in the video.

    When they're happy, offer to move your earlier tries to the Trash with delete_takes, so only the good take is left. \
    Then tell them where the flow and TapCap's project file are. They're worth keeping with the app: for \
    the next release, they can record it again. If the app runs on iPad, mention that it could have a preview as well.

    TapCap doesn't add captions, music, or cuts. For those they need a video editor.
    """
}
