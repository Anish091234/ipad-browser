//
//  PongGame.swift
//  DuoDeck
//
//  The scene that proves the concept: something on the upper half, controlled
//  from the lower half, that pauses when the device closes.
//
//  Physics are integrated by hand rather than handed to SKPhysicsWorld. Two
//  reasons, both of which matter beyond Pong: a hand-rolled step is
//  deterministic, so a save state restores to exactly the same game; and it
//  can be advanced N times per frame, which is how fast-forward works for
//  every core, not just this one.
//

import SpriteKit

final class PongGame: SKScene {

    // MARK: Tunables

    private let paddleSize = CGSize(width: 14, height: 90)
    private let ballRadius: CGFloat = 8
    private let paddleInset: CGFloat = 36
    private let playerSpeed: CGFloat = 520      // points per second
    private let aiMaxSpeed: CGFloat = 400       // deliberately beatable
    private let initialBallSpeed: CGFloat = 420
    private let maxBallSpeed: CGFloat = 900
    /// Every return speeds the rally up slightly, so points end.
    private let rallyAcceleration: CGFloat = 1.045

    // MARK: Nodes

    private let playerPaddle = SKShapeNode()
    private let aiPaddle = SKShapeNode()
    private let ball = SKShapeNode()
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let centerLine = SKShapeNode()

    // MARK: Simulation state (everything here is saved/restored)

    private var ballPosition: CGPoint = .zero
    private var ballVelocity: CGVector = .zero
    private var playerY: CGFloat = 0
    private var aiY: CGFloat = 0
    private var playerScore = 0
    private var aiScore = 0

    private var lastUpdate: TimeInterval = 0

    // MARK: Wiring

    /// Directions currently held. Owned by PongCore, read here.
    var heldInputs: Set<GameInput> = []
    /// Extra simulation steps per frame. 1 is native speed.
    var stepsPerFrame: Int = 1

    var accentColor: SKColor = SKColor(red: 0.37, green: 0.36, blue: 0.90, alpha: 1)

    // MARK: Lifecycle

    override func didMove(to view: SKView) {
        backgroundColor = .black
        scaleMode = .resizeFill
        buildNodes()
        resetMatch()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard size.width > 0, size.height > 0 else { return }
        layoutNodes()
    }

    private func buildNodes() {
        centerLine.strokeColor = SKColor(white: 1, alpha: 0.18)
        centerLine.lineWidth = 2
        addChild(centerLine)

        for paddle in [playerPaddle, aiPaddle] {
            paddle.path = CGPath(
                roundedRect: CGRect(origin: CGPoint(x: -paddleSize.width / 2,
                                                    y: -paddleSize.height / 2),
                                    size: paddleSize),
                cornerWidth: paddleSize.width / 2,
                cornerHeight: paddleSize.width / 2,
                transform: nil
            )
            paddle.lineWidth = 0
            addChild(paddle)
        }
        playerPaddle.fillColor = accentColor
        aiPaddle.fillColor = SKColor(white: 0.85, alpha: 1)

        ball.path = CGPath(ellipseIn: CGRect(x: -ballRadius, y: -ballRadius,
                                             width: ballRadius * 2,
                                             height: ballRadius * 2),
                           transform: nil)
        ball.fillColor = .white
        ball.lineWidth = 0
        addChild(ball)

        scoreLabel.fontSize = 34
        scoreLabel.fontColor = SKColor(white: 1, alpha: 0.55)
        scoreLabel.verticalAlignmentMode = .top
        addChild(scoreLabel)
    }

    private func layoutNodes() {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: size.width / 2, y: 0))
        path.addLine(to: CGPoint(x: size.width / 2, y: size.height))
        centerLine.path = path.copy(dashingWithPhase: 0, lengths: [10, 12])

        playerPaddle.position.x = paddleInset
        aiPaddle.position.x = size.width - paddleInset
        scoreLabel.position = CGPoint(x: size.width / 2, y: size.height - 16)
    }

    // MARK: Match flow

    func resetMatch() {
        playerScore = 0
        aiScore = 0
        playerY = size.height / 2
        aiY = size.height / 2
        serve(towardPlayer: Bool.random())
    }

    private func serve(towardPlayer: Bool) {
        ballPosition = CGPoint(x: size.width / 2, y: size.height / 2)
        // Never serve too close to horizontal, or the rally takes forever.
        let angle = CGFloat.random(in: -0.45...0.45) + (towardPlayer ? .pi : 0)
        ballVelocity = CGVector(dx: cos(angle) * initialBallSpeed,
                                dy: sin(angle) * initialBallSpeed)
    }

    // MARK: Frame

    override func update(_ currentTime: TimeInterval) {
        defer { lastUpdate = currentTime }
        guard lastUpdate > 0 else { return }

        // Clamped so a stall (backgrounding, a slow first frame) cannot
        // tunnel the ball straight through a paddle.
        let delta = min(currentTime - lastUpdate, 1.0 / 30.0)

        for _ in 0..<max(1, stepsPerFrame) {
            step(delta: CGFloat(delta))
        }
        syncNodes()
    }

    private func step(delta: CGFloat) {
        guard size.width > 0, size.height > 0 else { return }

        stepPlayer(delta: delta)
        stepAI(delta: delta)
        stepBall(delta: delta)
    }

    private func stepPlayer(delta: CGFloat) {
        var direction: CGFloat = 0
        if heldInputs.contains(.up) { direction += 1 }
        if heldInputs.contains(.down) { direction -= 1 }

        playerY += direction * playerSpeed * delta
        playerY = playerY.clamped(to: paddleSize.height / 2 ... size.height - paddleSize.height / 2)
    }

    private func stepAI(delta: CGFloat) {
        // Tracks the ball, but capped — an AI that simply matches ballY is
        // unbeatable and no fun.
        let target = ballVelocity.dx > 0 ? ballPosition.y : size.height / 2
        let difference = target - aiY
        let move = max(-aiMaxSpeed * delta, min(aiMaxSpeed * delta, difference))
        aiY += move
        aiY = aiY.clamped(to: paddleSize.height / 2 ... size.height - paddleSize.height / 2)
    }

    private func stepBall(delta: CGFloat) {
        ballPosition.x += ballVelocity.dx * delta
        ballPosition.y += ballVelocity.dy * delta

        // Top and bottom walls
        if ballPosition.y - ballRadius < 0 {
            ballPosition.y = ballRadius
            ballVelocity.dy = abs(ballVelocity.dy)
        } else if ballPosition.y + ballRadius > size.height {
            ballPosition.y = size.height - ballRadius
            ballVelocity.dy = -abs(ballVelocity.dy)
        }

        collide(withPaddleAt: paddleInset, paddleY: playerY, movingLeft: true)
        collide(withPaddleAt: size.width - paddleInset, paddleY: aiY, movingLeft: false)

        // Scoring
        if ballPosition.x < -ballRadius * 4 {
            aiScore += 1
            serve(towardPlayer: false)
        } else if ballPosition.x > size.width + ballRadius * 4 {
            playerScore += 1
            serve(towardPlayer: true)
        }
    }

    private func collide(withPaddleAt x: CGFloat, paddleY: CGFloat, movingLeft: Bool) {
        // Only test the paddle the ball is actually heading towards.
        guard movingLeft ? ballVelocity.dx < 0 : ballVelocity.dx > 0 else { return }

        let halfWidth = paddleSize.width / 2
        let surface = movingLeft ? x + halfWidth : x - halfWidth
        let crossed = movingLeft
            ? ballPosition.x - ballRadius <= surface
            : ballPosition.x + ballRadius >= surface
        guard crossed else { return }

        // Still has to be within the paddle vertically, or it is a miss.
        let overlap = abs(ballPosition.y - paddleY) <= paddleSize.height / 2 + ballRadius
        guard overlap else { return }

        ballPosition.x = movingLeft ? surface + ballRadius : surface - ballRadius

        // Where it hits the paddle sets the angle. This is the single thing
        // that makes Pong feel like a game of skill rather than luck.
        let offset = ((ballPosition.y - paddleY) / (paddleSize.height / 2)).clamped(to: -1...1)
        let bounceAngle = offset * (.pi / 3.2)
        let speed = min(hypot(ballVelocity.dx, ballVelocity.dy) * rallyAcceleration, maxBallSpeed)

        ballVelocity = CGVector(
            dx: (movingLeft ? 1 : -1) * speed * cos(bounceAngle),
            dy: speed * sin(bounceAngle)
        )
    }

    private func syncNodes() {
        playerPaddle.position.y = playerY
        aiPaddle.position.y = aiY
        ball.position = ballPosition
        scoreLabel.text = "\(playerScore)   \(aiScore)"
    }

    // MARK: Save state

    /// The complete simulation, and nothing else. Node positions are derived,
    /// so they are not stored.
    struct Snapshot: Codable {
        var ballX: Double
        var ballY: Double
        var velocityX: Double
        var velocityY: Double
        var playerY: Double
        var aiY: Double
        var playerScore: Int
        var aiScore: Int
    }

    func snapshot() -> Snapshot {
        Snapshot(
            ballX: ballPosition.x, ballY: ballPosition.y,
            velocityX: ballVelocity.dx, velocityY: ballVelocity.dy,
            playerY: playerY, aiY: aiY,
            playerScore: playerScore, aiScore: aiScore
        )
    }

    func restore(_ snapshot: Snapshot) {
        ballPosition = CGPoint(x: snapshot.ballX, y: snapshot.ballY)
        ballVelocity = CGVector(dx: snapshot.velocityX, dy: snapshot.velocityY)
        playerY = snapshot.playerY
        aiY = snapshot.aiY
        playerScore = snapshot.playerScore
        aiScore = snapshot.aiScore
        syncNodes()
    }
}
