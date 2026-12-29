#!/usr/bin/env python3
"""Writes the unsigned "Tiler" companion shortcut used by the Mac App Store edition.

The App Sandbox doesn't let an app move other apps' windows, so the Store edition asks
Apple's Shortcuts to do it. The shortcut receives JSON text such as

    {"app": "Safari", "index": 1, "x": 0, "y": 25, "w": 960, "h": 1055}

`index` counts that app's windows front to back, starting at 1. Coordinates are points
from the top left of the main display. The plist format follows the approach published by
Quadra (https://github.com/vulpini-br/quadra, MIT License, Copyright Vulpini).

Usage: python3 Scripts/make-shortcut.py OUTPUT.shortcut
"""
import plistlib
import sys
import uuid

ATTACHMENT = "WFTextTokenAttachment"
OBJECT_REPLACEMENT = "\ufffc"


def new_id():
    return str(uuid.uuid4()).upper()


def output_of(action_id, name):
    return {
        "Value": {"Type": "ActionOutput", "OutputUUID": action_id, "OutputName": name},
        "WFSerializationType": ATTACHMENT,
    }


def text_of(action_id, name):
    return {
        "Value": {
            "string": OBJECT_REPLACEMENT,
            "attachmentsByRange": {
                "{0, 1}": {"Type": "ActionOutput", "OutputUUID": action_id, "OutputName": name}
            },
        },
        "WFSerializationType": "WFTextTokenString",
    }


def action(identifier, **parameters):
    return {
        "WFWorkflowActionIdentifier": f"is.workflow.actions.{identifier}",
        "WFWorkflowActionParameters": parameters,
    }


def build_actions():
    dictionary, windows, window = new_id(), new_id(), new_id()
    keys = {key: new_id() for key in ("app", "index", "x", "y", "w", "h")}

    def value(key):
        return output_of(keys[key], "Dictionary Value")

    app_is_target = {
        "Property": "App Name", "Operator": 4, "Removable": True, "VariableOverrides": {},
        "Values": {"String": text_of(keys["app"], "Dictionary Value"), "Unit": 4},
    }
    resize = dict(WFConfiguration="Dimensions", WFWidth=value("w"), WFHeight=value("h"), WFBringToFront=False)
    target = output_of(window, "Item from List")
    return [
        action("detect.dictionary", UUID=dictionary,
               WFInput={"Value": {"Type": "ExtensionInput"}, "WFSerializationType": ATTACHMENT}),
        *(action("getvalueforkey", UUID=key_id, WFDictionaryKey=key, WFGetDictionaryValueType="Value",
                 WFInput=output_of(dictionary, "Dictionary")) for key, key_id in keys.items()),
        action("filter.windows", UUID=windows,
               WFContentItemSortProperty="Window Index", WFContentItemSortOrder="Smallest First",
               WFContentItemFilter={
                   "Value": {"WFActionParameterFilterPrefix": 1, "WFContentPredicateBoundedDate": False,
                             "WFActionParameterFilterTemplates": [app_is_target]},
                   "WFSerializationType": "WFContentPredicateTableTemplate"}),
        action("getitemfromlist", UUID=window, WFInput=output_of(windows, "Windows"),
               WFItemSpecifier="Item At Index", WFItemIndex=value("index")),
        # Resize, move, resize: apps may clamp the first size to the space at the old position.
        action("resizewindow", WFWindow=target, **resize),
        action("movewindow", WFWindow=target, WFPosition="Coordinates",
               WFXCoordinate=value("x"), WFYCoordinate=value("y"), WFBringToFront=False),
        action("resizewindow", WFWindow=target, **resize),
    ]


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    workflow = {
        "WFWorkflowClientVersion": "2700.0.0",
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowIcon": {"WFWorkflowIconStartColor": 463140863, "WFWorkflowIconGlyphNumber": 59511},
        "WFWorkflowImportQuestions": [],
        "WFWorkflowTypes": [],
        "WFWorkflowInputContentItemClasses": ["WFStringContentItem", "WFDictionaryContentItem"],
        "WFWorkflowOutputContentItemClasses": [],
        "WFWorkflowActions": build_actions(),
    }
    with open(sys.argv[1], "wb") as file:
        plistlib.dump(workflow, file, fmt=plistlib.FMT_BINARY)


if __name__ == "__main__":
    main()
