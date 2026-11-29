#!/usr/bin/env python3
# 1c-dev (lite) · © 2026 AliyuYahaya · github.com/AliyuYahaya/1c-dev-lite
"""Check a configuration or extension XML dump before /LoadConfigFromFiles.

Catches the load failures that 1C reports with rc=1 and an empty or vague log:
broken XML, objects missing from Configuration.xml (or listed without a file),
name/folder mismatches, duplicate UUIDs, missing forms, an extension compatibility
mode above the main configuration's, adopted objects that don't match the main
dump, adopted objects carrying tabular-section types without the tabular section,
and the rejected OneColumn home page template.

Usage: python3 extcheck.py <dump_dir> [--main <main_dump_dir>]
Exit code 0 = no errors (warnings allowed), 1 = errors found.
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

MD = "{http://v8.1c.ru/8.3/MDClasses}"
XR = "{http://v8.1c.ru/8.3/xcf/readable}"

FOLDERS = {
    "Languages": "Language", "Subsystems": "Subsystem", "StyleItems": "StyleItem", "Styles": "Style",
    "CommonPictures": "CommonPicture", "Interfaces": "Interface", "SessionParameters": "SessionParameter",
    "Roles": "Role", "CommonTemplates": "CommonTemplate", "FilterCriteria": "FilterCriterion",
    "CommonModules": "CommonModule", "CommonAttributes": "CommonAttribute", "ExchangePlans": "ExchangePlan",
    "XDTOPackages": "XDTOPackage", "WebServices": "WebService", "HTTPServices": "HTTPService",
    "WSReferences": "WSReference", "EventSubscriptions": "EventSubscription", "ScheduledJobs": "ScheduledJob",
    "SettingsStorages": "SettingsStorage", "FunctionalOptions": "FunctionalOption",
    "FunctionalOptionsParameters": "FunctionalOptionsParameter", "DefinedTypes": "DefinedType",
    "CommonCommands": "CommonCommand", "CommandGroups": "CommandGroup", "Constants": "Constant",
    "CommonForms": "CommonForm", "Catalogs": "Catalog", "Documents": "Document",
    "DocumentNumerators": "DocumentNumerator", "Sequences": "Sequence", "DocumentJournals": "DocumentJournal",
    "Enums": "Enum", "Reports": "Report", "DataProcessors": "DataProcessor",
    "InformationRegisters": "InformationRegister", "AccumulationRegisters": "AccumulationRegister",
    "ChartsOfCharacteristicTypes": "ChartOfCharacteristicTypes", "ChartsOfAccounts": "ChartOfAccounts",
    "AccountingRegisters": "AccountingRegister", "ChartsOfCalculationTypes": "ChartOfCalculationTypes",
    "CalculationRegisters": "CalculationRegister", "BusinessProcesses": "BusinessProcess", "Tasks": "Task",
    "ExternalDataSources": "ExternalDataSource", "Bots": "Bot", "IntegrationServices": "IntegrationService",
}

errors, warnings = [], []


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def parse(path):
    try:
        return ET.parse(path).getroot()
    except ET.ParseError as e:
        err(f"{path}: broken XML ({e})")
    except OSError as e:
        err(f"{path}: cannot read ({e})")
    return None


def version(mode):
    m = re.match(r"Version(\d+)_(\d+)_(\d+)", mode or "")
    return tuple(int(x) for x in m.groups()) if m else None


def config_info(root):
    """Returns (config element, properties element, list of (type, name) in ChildObjects)."""
    cfg = root.find(f"{MD}Configuration")
    if cfg is None:
        return None, None, []
    props = cfg.find(f"{MD}Properties")
    kids = cfg.find(f"{MD}ChildObjects")
    items = [(k.tag.replace(MD, ""), (k.text or "").strip()) for k in (kids if kids is not None else [])]
    return cfg, props, items


def text(props, tag):
    el = props.find(f"{MD}{tag}") if props is not None else None
    return (el.text or "").strip() if el is not None and el.text else ""


def object_info(path):
    """Returns (type, name, uuid, belonging, extended uuid, object element) for an object XML."""
    root = parse(path)
    if root is None or len(root) == 0:
        return None
    obj = root[0]
    props = obj.find(f"{MD}Properties")
    ext = props.find(f"{MD}ExtendedConfigurationObject") if props is not None else None
    return (obj.tag.replace(MD, ""), text(props, "Name"), obj.get("uuid"), text(props, "ObjectBelonging"),
            (ext.text or "").strip() if ext is not None and ext.text else "", obj)


def check(dump, main):
    conf = parse(dump / "Configuration.xml")
    if conf is None:
        return
    cfg, props, listed = config_info(conf)
    if cfg is None:
        err("Configuration.xml: no <Configuration> element")
        return
    is_ext = bool(text(props, "ConfigurationExtensionPurpose")) or text(props, "ObjectBelonging") == "Adopted"
    prefix = text(props, "NamePrefix")

    # Objects on disk vs ChildObjects.
    on_disk = {}
    for folder, kind in FOLDERS.items():
        for f in sorted((dump / folder).glob("*.xml")) if (dump / folder).is_dir() else []:
            on_disk[(kind, f.stem)] = f
    listed_set = set(listed)
    for key in listed:
        if listed.count(key) > 1:
            err(f"Configuration.xml lists {key[0]}.{key[1]} more than once")
    for key, f in on_disk.items():
        if key not in listed_set:
            err(f"{f.relative_to(dump)}: not listed in Configuration.xml <ChildObjects> "
                f"(1C: 'Unknown metadata object - {key[0]}.{key[1]}')")
    for kind, name in listed_set:
        if (kind, name) not in on_disk and kind in FOLDERS.values():
            err(f"Configuration.xml lists {kind}.{name} but {kind_folder(kind)}/{name}.xml is missing")

    # Each object file.
    uuids = {}
    main_objects = load_main(main) if main else {}
    for (kind, name), f in on_disk.items():
        info = object_info(f)
        if info is None:
            continue
        otype, oname, ouuid, belonging, extended, obj = info
        rel = f.relative_to(dump)
        if otype != kind:
            err(f"{rel}: root element is {otype}, folder says {kind}")
        if oname != name:
            err(f"{rel}: Properties/Name is '{oname}', file name is '{name}'")
        if ouuid:
            uuids.setdefault(ouuid, []).append(str(rel))
        if is_ext and belonging != "Adopted" and prefix and not name.startswith(prefix) and kind != "Language":
            warn(f"{rel}: own object '{name}' does not start with the extension prefix '{prefix}'")
        if belonging == "Adopted" and not extended:
            err(f"{rel}: adopted object without <ExtendedConfigurationObject>")
        if belonging == "Adopted":
            check_adopted_types(obj, rel)
        if belonging == "Adopted" and main_objects:
            target = main_objects.get((kind, name))
            if target is None:
                err(f"{rel}: adopted {kind}.{name} does not exist in the main dump")
            elif extended and extended != target:
                err(f"{rel}: <ExtendedConfigurationObject> {extended} is not the main object's uuid {target}")
        check_forms(dump, f, obj, rel)

    for u, files in uuids.items():
        if len(files) > 1:
            err(f"uuid {u} is used by more than one object: {', '.join(files)}")

    # Extension compatibility mode vs main.
    if is_ext:
        ext_mode = text(props, "ConfigurationExtensionCompatibilityMode")
        if main:
            mroot = parse(main / "Configuration.xml")
            if mroot is not None:
                _, mprops, _ = config_info(mroot)
                main_mode = text(mprops, "CompatibilityMode")
                ev, mv = version(ext_mode), version(main_mode)
                if ev and mv and ev > mv:
                    err(f"ConfigurationExtensionCompatibilityMode {ext_mode} is above the main "
                        f"CompatibilityMode {main_mode}: /UpdateDBCfg fails with rc=101. Use {main_mode}.")
        elif ext_mode:
            warn(f"extension compatibility mode is {ext_mode}; pass --main to check it against the main configuration")

    # Home page template rejected on load.
    home = dump / "Ext" / "HomePageWorkArea.xml"
    if home.exists() and "OneColumn" in home.read_text(encoding="utf-8-sig", errors="replace"):
        err("Ext/HomePageWorkArea.xml: WorkingAreaTemplate OneColumn is rejected on load; use "
            "TwoColumnsEqualWidth with an empty right column")

    # Every XML under the dump must at least parse.
    for f in dump.rglob("*.xml"):
        if f.parent == dump or f.parent.name in FOLDERS:
            continue
        parse(f)


def kind_folder(kind):
    return next((k for k, v in FOLDERS.items() if v == kind), kind + "s")


def check_adopted_types(obj, rel):
    """Tabular-section generated types in an adopted object need the tabular section adopted too (else rc=1, empty log)."""
    info = obj.find(f"{MD}InternalInfo")
    if info is None:
        return
    kids = obj.find(f"{MD}ChildObjects")
    adopted_ts = set()
    for ts in (kids.findall(f"{MD}TabularSection") if kids is not None else []):
        name = ts.find(f"{MD}Properties/{MD}Name")
        if name is not None and name.text:
            adopted_ts.add(name.text.strip())
    for gt in info.findall(f"{XR}GeneratedType"):
        if gt.get("category") in ("TabularSection", "TabularSectionRow"):
            ts_name = (gt.get("name") or "").split(".")[-1]
            if ts_name not in adopted_ts:
                err(f"{rel}: generated type {gt.get('name')} but tabular section '{ts_name}' is not adopted; "
                    f"keep only the Object, Ref, Selection, List and Manager types (load fails rc=1, empty log)")


def check_forms(dump, f, obj, rel):
    kids = obj.find(f"{MD}ChildObjects")
    if kids is None:
        return
    base = f.with_suffix("")
    for form in kids.findall(f"{MD}Form"):
        name = (form.text or "").strip()
        if not (base / "Forms" / f"{name}.xml").exists():
            err(f"{rel}: lists form '{name}' but Forms/{name}.xml is missing")
        if not (base / "Forms" / name / "Ext" / "Form.xml").exists():
            err(f"{rel}: form '{name}' has no Forms/{name}/Ext/Form.xml")
    if base.joinpath("Forms").is_dir():
        listed = {(x.text or "").strip() for x in kids.findall(f"{MD}Form")}
        for x in base.joinpath("Forms").glob("*.xml"):
            if x.stem not in listed:
                err(f"{rel}: Forms/{x.name} exists but the form is not listed in the object's <ChildObjects>")


def load_main(main):
    found = {}
    for folder, kind in FOLDERS.items():
        d = main / folder
        if not d.is_dir():
            continue
        for f in d.glob("*.xml"):
            try:
                with open(f, "rb") as fh:
                    head = fh.read(4096).decode("utf-8", "replace")
            except OSError:
                continue
            m = re.search(r'<%s uuid="([0-9a-f-]+)"' % kind, head)
            if m:
                found[(kind, f.stem)] = m.group(1)
    return found


def main_cli(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 2
    dump = Path(argv[0])
    main = Path(argv[argv.index("--main") + 1]) if "--main" in argv else None
    if not (dump / "Configuration.xml").exists():
        print(f"{dump}: no Configuration.xml (is this a dump folder?)")
        return 1
    check(dump, main)
    for w in warnings:
        print("warning:", w)
    for e in errors:
        print("error:", e)
    print(f"extcheck: {len(errors)} error(s), {len(warnings)} warning(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main_cli(sys.argv[1:]))
