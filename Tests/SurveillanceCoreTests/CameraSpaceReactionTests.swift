import Testing
@testable import SurveillanceCore

/// Stage 1 camera-space facing applies to event occurrences as well as base clips.
@Suite struct CameraSpaceReactionTests {
    typealias R = ReactionClipTrackerTests

    @Test(arguments: [(10, 10, "n"), (10, -10, "e"), (-10, 10, "w"), (-10, -10, "s")])
    func hurtKeepsProjectedEventFacingAfterTurning(x: Int, y: Int, expected: String) throws {
        var tracker = try ReactionClipTracker.bundled()
        var body = R.enemy(3, .improperSearchDaemon)
        body.velocity = VecQ8(unitsX: x, unitsY: y)
        let event = R.event(.entityDamaged, 3, tick: 100)
        tracker.ingest(R.result(100, [event]), previousEnemies: [body], currentEnemies: [body],
                       enemyDirection: ClipFrameLibrary.cameraSpaceDirection(forFacing:))
        let occurrence = ClipOccurrence(direction: expected, startTick: 100)
        #expect(tracker.reactions[body.id]?.occurrence == occurrence)

        body.velocity = VecQ8(unitsX: -x, unitsY: -y)
        tracker.ingest(R.result(101, []), previousEnemies: [body], currentEnemies: [body],
                       enemyDirection: ClipFrameLibrary.cameraSpaceDirection(forFacing:))
        var snapshot = try R.snapshot(tick: 101, enemies: [R.sprite(3, .improperSearchDaemon, clip: nil)])
        tracker.apply(to: &snapshot)
        #expect(snapshot.enemies[0].reactionOccurrence == occurrence)
        let nextDirection = ClipFrameLibrary.cameraSpaceDirection(forFacing: body.velocity)
        tracker.ingest(R.result(102, [R.event(.entityDamaged, 3, tick: 102)]),
                       previousEnemies: [body], currentEnemies: [body],
                       enemyDirection: ClipFrameLibrary.cameraSpaceDirection(forFacing:))
        #expect(tracker.reactions[body.id]?.occurrence == ClipOccurrence(direction: nextDirection, startTick: 102))
    }

    @Test func defeatUsesProjectedFacingFromRemovedEnemy() throws {
        var tracker = try ReactionClipTracker.bundled()
        var body = R.enemy(4, .improperSearchDaemon)
        body.velocity = VecQ8(unitsX: 10, unitsY: 10)
        tracker.ingest(R.result(200, [R.event(.entityDied, 4, tick: 200)]),
                       previousEnemies: [body], currentEnemies: [],
                       enemyDirection: ClipFrameLibrary.cameraSpaceDirection(forFacing:))
        var snapshot = try R.snapshot(tick: 200)
        tracker.apply(to: &snapshot)
        let remains = try #require(snapshot.defeated.first)
        #expect(remains.direction == "n")
        #expect(remains.heldClipOccurrence == ClipOccurrence(direction: "n", startTick: 200))
    }

    @Test(arguments: [ArchetypeID.fogAnalyticsCloud, .sutroSignalWitch, .victorianVendor])
    func transitionCommitUsesProjectedEventFacing(role: ArchetypeID) throws {
        var tracker = try ReactionClipTracker.bundled()
        var before = CommitClipTests.enemy(5, role, .telegraph)
        before.velocity = VecQ8(unitsX: 10, unitsY: 10)
        var after = before
        after.state = .cooldown
        tracker.ingest(R.result(300, []), previousEnemies: [before], currentEnemies: [after],
                       enemyDirection: ClipFrameLibrary.cameraSpaceDirection(forFacing:))
        #expect(tracker.commits[after.id]?.occurrence == ClipOccurrence(direction: "n", startTick: 300))
    }

    @Test func contactCommitUsesProjectedEventFacingWithoutChangingPlayerFacing() throws {
        var tracker = try ReactionClipTracker.bundled()
        var body = R.enemy(6, .autonomousInformant)
        body.velocity = VecQ8(unitsX: 10, unitsY: 10)
        let hit = AuthoritativeEvent(tick: 400, phase: 12, type: .playerDamaged,
                                     primary: EntityID(1), secondary: body.id, insertion: 0)
        tracker.ingest(R.result(400, [hit]), previousEnemies: [body], currentEnemies: [body],
                       playerDirection: "w", enemyDirection: ClipFrameLibrary.cameraSpaceDirection(forFacing:))
        #expect(tracker.commits[body.id]?.occurrence == ClipOccurrence(direction: "n", startTick: 400))
        #expect(tracker.playerReaction?.occurrence == ClipOccurrence(direction: "w", startTick: 400))
    }
}
