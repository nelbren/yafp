// JavaScript for Automation. Retain the verified NSRunningApplication instance.
ObjC.import("AppKit");

function identity(app) {
    if (Number(app.activationPolicy) !== 0 || app.terminated || !app.finishedLaunching)
        return null;
    const pid = app.processIdentifier;
    const bundle = ObjC.unwrap(app.bundleIdentifier);
    const path = ObjC.unwrap(app.bundleURL.path);
    const exe = ObjC.unwrap(app.executableURL.path);
    const launch = app.launchDate.timeIntervalSince1970;
    if (!(pid > 1 && bundle && path && exe && launch > 0)) return null;
    return {pid, bundle, path, exe, launch};
}

function owner(pid) {
    const task = $.NSTask.alloc.init;
    const pipe = $.NSPipe.pipe;
    task.launchPath = "/bin/ps";
    task.arguments = ["-p", String(pid), "-o", "uid="];
    task.standardOutput = pipe;
    task.launch;
    task.waitUntilExit;
    if (task.terminationStatus !== 0) return "";
    return ObjC.unwrap($.NSString.alloc.initWithDataEncoding(
        pipe.fileHandleForReading.readDataToEndOfFile, $.NSUTF8StringEncoding)).trim();
}

function run(argv) {
    const apps = $.NSWorkspace.sharedWorkspace.runningApplications;
    return inspect(apps, argv, owner);
}

function inspect(apps, argv, getOwner) {
    const expected = argv.length ? JSON.stringify(JSON.parse(argv[0])) : null;
    const rows = [];
    for (let i = 0; i < apps.count; ++i) {
        const app = apps.objectAtIndex(i);
        const row = identity(app);
        if (!row) continue;
        if (!argv.length) rows.push(row);
        else if (JSON.stringify(row) === expected) {
            if (getOwner(row.pid) !== argv[1] || JSON.stringify(identity(app)) !== expected)
                return "changed";
            if (!app.terminate) return "denied";
            for (let tick = 0; tick < 20; ++tick) {
                $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.25));
                if (app.terminated) return "closed";
            }
            return "pending";
        }
    }
    return argv.length ? "changed" : JSON.stringify(rows);
}
