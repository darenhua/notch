#if DEBUG
    import AppKit

    extension AppDelegate {
        func demo() {
            let args = CommandLine.arguments
            if args.contains("--projects") {
                model.go(.projects)
                model.sampleProject = args.contains("--example")
                window.setContentSize(
                    NSSize(
                        width: args.contains("--compact") ? 960 : 1240,
                        height: args.contains("--compact") ? 660 : 784))
                window.center()
                print("capture projects", window.windowNumber)
                fflush(stdout)
                return
            }
            if args.contains("--lifecycle") {
                Task {
                    do {
                        try await exercisePanels()
                        exit(0)
                    } catch {
                        print(error.localizedDescription)
                        exit(1)
                    }
                }
                return
            }
            if args.contains("--notch") {
                window.orderOut(nil)
                dropdown?.reveal()
            }
            guard args.contains("--walkthrough") else { return }
            let m = model!
            let screens: [(String, () -> Void)] = [
                ("day", { m.suggest(auto: true) }),
                (
                    "week",
                    {
                        m.go(.week)
                        m.proposeWeek()
                    }
                ),
                (
                    "reflect",
                    {
                        m.go(.reflect)
                        m.setNotes(
                            "I reopened the original invitation link on a different device. The saved count was missing. It worked in the original browser, so we need to decide whether the link should identify the guest."
                        )
                        m.reflect()
                        m.message = nil
                    }
                ),
                (
                    "history",
                    {
                        m.previewOrCommit()
                        m.message = nil
                    }
                ),
                ("settings", { m.go(.settings) }),
                (
                    "review",
                    {
                        m.go(.week)
                        m.sheet = .review(m.review)
                    }
                ),
                (
                    "closed",
                    {
                        m.sheet = nil
                        self.window.orderOut(nil)
                        self.dropdown?.reveal()
                    }
                ),
            ]
            for (i, item) in screens.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 1.45) {
                    item.1()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.58) {
                        print(
                            "capture", item.0, self.window.windowNumber,
                            self.window.attachedSheet?.windowNumber ?? 0)
                        fflush(stdout)
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(screens.count) * 1.45) { NSApp.terminate(nil) }
        }

        // Isolated, opt-in hardware smoke test. Run with --fixture execution 18 --lifecycle.
        // The real Metal view and AppKit panels are used. No user workspace is opened.
        private func exercisePanels() async throws {
            func settle(_ seconds: Double) async throws {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
            guard let aura, let dropdown else { throw CueError("The overlay could not start.") }
            let planner = model!
            let start = planner.now
            let first = NSWorkspace.shared.frontmostApplication?.processIdentifier
            window.orderOut(nil)
            try await settle(2)
            try Checks.require(aura.frameCount > 1 && !window.isVisible, "residency and animated edge")
            dropdown.reveal()
            try await settle(1)
            try Checks.require(dropdown.isOpen && !NSApp.windows.contains(where: \.isKeyWindow), "non-key notch")
            try dropdown.checkHover()
            let same = first == NSWorkspace.shared.frontmostApplication?.processIdentifier
            print("PASS closed planner, moving edge, non-key notch. Front app unchanged:", same)
            dropdown.dismiss()
            try planner.data.finish(Moment.resolve(planner.data, at: start).block, at: start)
            refresh(force: true)
            try await settle(2)
            let count = aura.frameCount
            try await settle(2)
            try Checks.require(
                aura.frameCount == count && !Moment.resolve(planner.data, at: start).glowing,
                "stop drawing between blocks")
            print("PASS fade, then zero additional Metal frames between blocks")
            planner.nowSource = { Day.at(Fixtures.friday, 14, 24) }
            refresh(force: true)
            try await settle(1.5)
            try Checks.require(aura.frameCount > count, "next block starts")
            sleeping = true
            refresh(force: true)
            try await settle(0.4)
            let asleep = aura.frameCount
            try await settle(1)
            try Checks.require(aura.frameCount == asleep, "suspended display")
            planner.nowSource = { Day.at(Fixtures.friday, 16, 10) }
            sleeping = false
            refresh(force: true)
            try await settle(1.5)
            try Checks.require(
                aura.frameCount > asleep
                    && Moment.resolve(planner.data, at: planner.now).block.title == "Test the whole flow",
                "wake at current block")
            print("PASS simulated sleep, new clock, resumed edge at current block")
            planner.data.preferences.paused = true
            try await settle(2)
            let paused = aura.frameCount
            try await settle(1)
            try Checks.require(aura.frameCount == paused, "pause reminders")
            print("PASS pause stops the renderer")
        }

    }
#endif
