import XCTest
@testable import SquadCore

final class UsageMetricsTests: XCTestCase {
    func testParseClaudeJSONLDeduplicatesStreamingChunksAndAggregates() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]

        let twoHoursAgo = iso.string(from: now.addingTimeInterval(-2 * 3600))
        let twoDaysAgo = iso.string(from: now.addingTimeInterval(-2 * 86400))

        // First two lines share message.id "msg_stream_1" (streaming chunk update) -> should only count once (4000 tokens)!
        let jsonl = """
        {"sessionId":"s1","timestamp":"\(twoHoursAgo)","message":{"id":"msg_stream_1","model":"claude-sonnet-4","usage":{"input_tokens":1000,"output_tokens":50,"cache_read_input_tokens":2000,"cache_creation_input_tokens":500}}}
        {"sessionId":"s1","timestamp":"\(twoHoursAgo)","message":{"id":"msg_stream_1","model":"claude-sonnet-4","usage":{"input_tokens":1000,"output_tokens":500,"cache_read_input_tokens":2000,"cache_creation_input_tokens":500}}}
        {"sessionId":"s2","timestamp":"\(twoDaysAgo)","message":{"id":"msg_2","model":"claude-opus-4","usage":{"input_tokens":2000,"output_tokens":1000}}}
        """

        let records = UsageMetricsService.parseClaudeJSONL(data: Data(jsonl.utf8))
        XCTAssertEqual(records.count, 2)
        XCTAssertEqual(records[0].totalTokens, 4000)
        XCTAssertEqual(records[1].totalTokens, 3000)

        let snapshot = UsageMetricsService.aggregate(
            records: records,
            profiles: SubscriptionProfile.defaults,
            timeRange: .last7Days,
            now: now,
            claudeAuthBanner: "OAuth expired — run /login in Claude Code"
        )
        let claude = snapshot.summaries[.claude]
        XCTAssertNotNil(claude)
        XCTAssertEqual(claude?.fiveHourTokens, 4000)
        XCTAssertEqual(claude?.fiveHourMessages, 1)
        XCTAssertEqual(claude?.sevenDayTokens, 7000)
        XCTAssertEqual(claude?.thirtyDaySessionCount, 2)
        XCTAssertGreaterThan(claude?.thirtyDayCostUSD ?? 0, 0)
        XCTAssertFalse(claude?.isLiveQuota ?? true)
        XCTAssertEqual(claude?.statusBanner, "OAuth expired — run /login in Claude Code")
        XCTAssertFalse(claude?.metricBars.isEmpty ?? true)
    }

    func testParseAgyUsageJSONProducesGeminiAndClaudeGPTBars() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-11T22:50:00Z")!
        let agyJSON = """
        {
          "status": "SUCCESS",
          "command": {
            "name": "usage",
            "data": {
              "groups": [
                {
                  "name": "Gemini Models",
                  "buckets": [
                    {
                      "id": "gemini-weekly",
                      "name": "Weekly Limit Remaining",
                      "window": "weekly",
                      "remaining_fraction": 0.68,
                      "reset_time": "2026-12-13T12:50:00Z"
                    },
                    {
                      "id": "gemini-5h",
                      "name": "Five Hour Limit Remaining",
                      "window": "5h",
                      "remaining_fraction": 0.92,
                      "reset_time": "2026-12-12T03:50:00Z"
                    }
                  ]
                },
                {
                  "name": "Claude and GPT models",
                  "buckets": [
                    {
                      "id": "3p-weekly",
                      "name": "Weekly Limit Remaining",
                      "window": "weekly",
                      "remaining_fraction": 1.0
                    },
                    {
                      "id": "3p-5h",
                      "name": "Five Hour Limit Remaining",
                      "window": "5h",
                      "remaining_fraction": 1.0
                    }
                  ]
                }
              ]
            }
          }
        }
        """

        let parsed = try XCTUnwrap(AgyUsageParser.parse(data: Data(agyJSON.utf8), now: now))
        XCTAssertEqual(parsed.geminiBars.count, 2)
        XCTAssertEqual(parsed.claudeGPTBars.count, 2)
        // 5h ordered before weekly; max used = 1 - 0.68 = 0.32
        XCTAssertEqual(parsed.geminiBars[0].label, "Gemini · 5h Window")
        XCTAssertEqual(parsed.geminiBars[0].valueText, "8% used (92% left)")
        XCTAssertEqual(parsed.geminiBars[0].subtitle, "Resets in 5h 00m")
        XCTAssertEqual(parsed.geminiBars[1].label, "Gemini · Weekly Limit")
        XCTAssertEqual(parsed.geminiBars[1].valueText, "32% used (68% left)")
        XCTAssertEqual(parsed.geminiBars[1].subtitle, "Resets in 1d 14h")
        XCTAssertEqual(parsed.geminiPrimaryUsedFraction, 0.32, accuracy: 0.001)

        let agg = UsageMetricsService.aggregate(
            records: [],
            profiles: SubscriptionProfile.defaults,
            timeRange: .last7Days,
            now: now,
            agyQuota: parsed
        )
        let gemini = try XCTUnwrap(agg.summaries[.gemini])
        XCTAssertTrue(gemini.isLiveQuota)
        XCTAssertEqual(gemini.primaryDisplayLabel, "32%")
        XCTAssertEqual(gemini.metricBars.count, 4)
    }

    func testParseClaudeOAuthUsageResponse() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-11T22:50:00Z")!
        let oauthJSON = """
        {
          "five_hour": { "utilization": 37.0, "resets_at": "2026-12-12T01:50:00Z" },
          "seven_day": { "utilization": 26.0, "resets_at": "2026-12-15T22:50:00Z" },
          "seven_day_opus": null,
          "seven_day_sonnet": { "utilization": 4.0, "resets_at": "2026-12-15T22:50:00Z" },
          "extra_usage": { "is_enabled": true, "monthly_limit": 5000.0, "used_credits": 1250.0, "utilization": 25.0 }
        }
        """

        let parsed = try XCTUnwrap(ClaudeOAuthUsageParser.parse(data: Data(oauthJSON.utf8), now: now))
        XCTAssertEqual(parsed.primaryUsedFraction, 0.37, accuracy: 0.001)
        XCTAssertEqual(parsed.bars.count, 4)
        XCTAssertEqual(parsed.bars[0].label, "5h Session Limit")
        XCTAssertEqual(parsed.bars[0].valueText, "37% used")
        XCTAssertEqual(parsed.bars[0].subtitle, "Resets in 3h 00m")
        XCTAssertEqual(parsed.bars[3].label, "Extra Usage")
    }

    func testParseClaudeLiveBridgeJSON() throws {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        let bridgeJSON = """
        {
          "updated_at": 1764999900,
          "rate_limits": {
            "five_hour": { "used_percentage": 42.0, "resets_at": 1765010800 },
            "seven_day": { "used_percentage": 18.0, "resets_at": 1765500000 }
          }
        }
        """
        let parsed = try XCTUnwrap(ClaudeLiveBridgeParser.parse(data: Data(bridgeJSON.utf8), now: now))
        XCTAssertEqual(parsed.primaryUsedFraction, 0.42, accuracy: 0.001)
        XCTAssertEqual(parsed.bars.count, 2)
    }

    func testParseGeminiSessionJSON() {
        let json = """
        {
          "sessionId": "gem-123",
          "messages": [
            {
              "timestamp": "2026-12-08T18:00:00Z",
              "model": "gemini-2.5-pro",
              "tokens": { "input": 1500, "output": 800, "cached": 300 }
            }
          ]
        }
        """
        let records = UsageMetricsService.parseGeminiSessionJSON(data: Data(json.utf8))
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records[0].provider, .gemini)
        XCTAssertEqual(records[0].totalTokens, 2600)
        XCTAssertEqual(records[0].sessionID, "gem-123")
    }
}
