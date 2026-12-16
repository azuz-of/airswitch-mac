#!/usr/bin/env python3
"""Builds the two iPhone shortcuts, "To Mac" and "To iPhone", into build/.

They contain this Mac's secret token, so do not share the generated files.
"""
import plistlib, subprocess, sys, uuid
from pathlib import Path

BUILD = Path(__file__).resolve().parent / "build"


def new_id():
    return str(uuid.uuid4()).upper()


def action(name, **params):
    return {"WFWorkflowActionIdentifier": f"is.workflow.actions.{name}", "WFWorkflowActionParameters": params}


def output(uid, name):
    return {"OutputUUID": uid, "OutputName": name, "Type": "ActionOutput"}


def bluetooth(on):
    return action("bluetooth.set", OnValue=on)


def wait(seconds):
    return action("delay", WFDelayTime=seconds)


def steps(token, command):
    number, text = new_id(), new_id()
    prefix = f"airswitch:{token}:"
    message = {
        "Value": {"string": f"{prefix}\ufffc:{command}",
                  "attachmentsByRange": {f"{{{len(prefix)}, 1}}": output(number, "Random Number")}},
        "WFSerializationType": "WFTextTokenString",
    }
    return [
        action("number.random", UUID=number, WFRandomNumberMinimum="1", WFRandomNumberMaximum="999999999"),
        action("gettext", UUID=text, WFTextActionText=message),
        action("setclipboard", WFLocalOnly=False,
               WFInput={"Value": output(text, "Text"), "WFSerializationType": "WFTextTokenAttachment"}),
        wait(4),   # Universal Clipboard needs Bluetooth, so let the message arrive first
        bluetooth(False),
        wait(10),  # the Mac takes the headset or lets go of it
        bluetooth(True),
    ]


def build(name, actions):
    workflow = {
        "WFWorkflowActions": actions,
        "WFWorkflowClientVersion": "2605.0.5",
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowIcon": {"WFWorkflowIconStartColor": 463140863, "WFWorkflowIconGlyphNumber": 59511},
        "WFWorkflowImportQuestions": [], "WFWorkflowInputContentItemClasses": [], "WFWorkflowTypes": [],
    }
    raw, signed = BUILD / "unsigned.shortcut", BUILD / f"{name}.shortcut"
    raw.write_bytes(plistlib.dumps(workflow, fmt=plistlib.FMT_BINARY))
    try:
        subprocess.run(["shortcuts", "sign", "--mode", "people-who-know-me", "-i", raw, "-o", signed], check=True)
    finally:
        raw.unlink()
    print(signed)


found = subprocess.run(["defaults", "read", "local.airswitch", "token"], capture_output=True, text=True)
if found.returncode:
    sys.exit("Run ./build.sh and open build/AirSwitch.app once first.")
token = found.stdout.strip()
build("To Mac", steps(token, "take"))
# "Change Playback Destination" goes last, but it must be added by hand: it stores a device on the iPhone.
build("To iPhone", steps(token, "give") + [wait(3)])
