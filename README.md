# AutoRaise & Launcher    ![](Launcher/Images.xcassets/AppIcon.appiconset/AutoRaise_32.png)                  


This project consists of two components: AutoRaise and Launcher. 

The **AutoRaise** binary is written and maintained by Stefan Post at https://github.com/sbmpost/AutoRaise. From the readme:

> When you hover a window it will be raised to the front (with a delay of your choosing) and gets the focus. There is also an option to warp the mouse to the center of the activated window when using the cmd-tab key combination.
> 
> See also: https://stackoverflow.com/questions/98310/focus-follows-mouse-plus-auto-raise-on-mac-os-x

While AutoRaise is concerned with GUI window and mouse behaviour, as a command line application it lacks a GUI itself.

Here's where the **Launcher** app bundle comes into play: a menubar application that allows to control and configure the AutoRaise binary. A mouse click on it's menubar icon opens the preferences, where AutoRaise can be enabled/disabled, configured and quit. Preferences will be saved between sessions. A right click on the icon is a shortcut to start/stop AutoRaise.

Please note that this project does not alter the upstream AutoRaise code, it merely wraps an app bundle around it for convenience.

## Installing

Download the latest `AutoRaise.dmg` from https://github.com/sbmpost/AutoRaise/releases/latest, open it and drag AutoRaise.app into your Applications folder. The app bundle includes a copy of the AutoRaise cli binary. macOS 12 or later is required.

## Building from source

Simply clone, open and build this project in XCode. 

Like upstream XCode will first build the AutoRaise binary by running

`g++ -O2 -Wall -fobjc-arc -D"NS_FORMAT_ARGUMENT(A)=" -DSKYLIGHT_AVAILABLE=1 -DEXPERIMENTAL_FOCUS_FIRST -DALTERNATIVE_TASK_SWITCHER -DOLD_ACTIVATION_METHOD -o AutoRaise AutoRaise.mm -framework AppKit -F /System/Library/PrivateFrameworks -framework SkyLight`

and include it when finally building the Launcher app bundle (AutoRaise.app).

To install copy AutoRaise.app into the `/Applications` folder and/or the AutoRaise binary to e.g. `/usr/local/bin`

## Running & Configuring

Open AutoRaise.app, click on the menubar icon and use the AutoRaise switch (or right click the icon) to enable/disable AutoRaise with default settings. If you hide the menubar icon, open AutoRaise.app again to get back to the preferences. Preferences are saved between sessions in the default `~/Library/Preferences` folder.
On first launch the preferences open with a button to grant access for AutoRaise in _System Settings > Privacy & Security > Accessibility_. If AutoRaise is enabled there already but the preferences keep asking, remove it from that list **completely** (clicking the minus) and grant access again. This happens when the entry belongs to another build of AutoRaise.

More options to run and configure AutoRaise are explained in the upstream project's Readme.
