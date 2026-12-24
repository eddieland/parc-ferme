import Foundation
import Testing

@testable import ParcFermeKit

/// What the tests of alarms share. Unless a test says otherwise, the person is in London, awake from 8 am to 11 pm.
protocol AlarmPlanning {}

extension AlarmPlanning {
    var london: TimeZone { zone("Europe/London") }
    var newYork: TimeZone { zone("America/New_York") }
    var sydney: TimeZone { zone("Australia/Sydney") }
    /// Sunday, 1:00 AM in London.
    var atNight: String { "2030-03-10T01:00:00Z" }

    func settings(_ change: ((inout ReminderSettings) -> Void)? = nil) -> ReminderSettings {
        var settings = ReminderSettings()
        settings.notifies = true
        change?(&settings)
        return settings
    }

    func plan(
        _ season: Season, _ settings: ReminderSettings, record: ReminderRecord = ReminderRecord(),
        access: ReminderAccess = ReminderAccess(canNotify: true, canSetAlarms: true), isOpen: Bool = false,
        at now: String = "2030-03-08T12:00:00Z", in timeZone: TimeZone? = nil
    ) -> ReminderPlan {
        ReminderPlan(
            season: season, settings: settings, record: record, access: access, isOpen: isOpen, now: date(now),
            timeZone: timeZone ?? london, locale: Locale(identifier: "en_US"))
    }

    /// The record after this plan was applied.
    func applied(_ plan: ReminderPlan) -> ReminderRecord {
        var record = ReminderRecord()
        record.notifications = plan.notifications
        record.alarms = plan.alarms
        record.changes = plan.changes
        record.suspended = plan.suspended
        record.told = plan.told
        record.shown = plan.shown
        record.announcing = plan.announcing
        return record
    }

    func race(_ time: String, status: Race.Status = .scheduled) -> Season {
        var race = Race.sample(times: [.race: time])
        race.status = status
        return .sample(race)
    }

    func reference(_ season: Season, _ kind: SessionKind = .race, race index: Int = 0) -> SessionReference {
        season.reference(to: kind, of: season.races[index])
    }

    func mark(of session: SessionReference, _ start: String) -> SessionMark {
        SessionMark(session: session, start: date(start))
    }

    /// The questions in the evening, without the notifications for the sessions themselves.
    func offers(_ plan: ReminderPlan) -> [PlannedNotification] {
        plan.notifications.filter { [.offer, .offers].contains($0.kind) }
    }

    /// Settings with a yes for the first race.
    func yes(_ season: Season, _ change: ((inout ReminderSettings) -> Void)? = nil) -> ReminderSettings {
        settings { settings in
            settings.answer(true, for: reference(season))
            change?(&settings)
        }
    }
}
