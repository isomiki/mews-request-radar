enum Label { critical, high, medium, low, unscored }

extension LabelX on Label {
  String get text {
    switch (this) {
      case Label.critical:
        return 'CRITICAL';
      case Label.high:
        return 'HIGH';
      case Label.medium:
        return 'MEDIUM';
      case Label.low:
        return 'LOW';
      case Label.unscored:
        return 'UNSCORED';
    }
  }

  static Label fromString(String? s) {
    switch (s) {
      case 'CRITICAL':
        return Label.critical;
      case 'HIGH':
        return Label.high;
      case 'MEDIUM':
        return Label.medium;
      case 'LOW':
        return Label.low;
      default:
        return Label.unscored;
    }
  }
}

class SubScores {
  final int guestImpact;
  final int timeSensitivity;
  final int operationalComplexity;
  final int failureRisk;
  final int revenueLoyaltyImpact;

  SubScores({
    required this.guestImpact,
    required this.timeSensitivity,
    required this.operationalComplexity,
    required this.failureRisk,
    required this.revenueLoyaltyImpact,
  });

  factory SubScores.fromJson(Map<String, dynamic> j) => SubScores(
    guestImpact: (j['guest_impact'] as num).toInt(),
    timeSensitivity: (j['time_sensitivity'] as num).toInt(),
    operationalComplexity: (j['operational_complexity'] as num).toInt(),
    failureRisk: (j['failure_risk'] as num).toInt(),
    revenueLoyaltyImpact: (j['revenue_loyalty_impact'] as num).toInt(),
  );
}

class Scoring {
  final int compositeScore;
  final Label label;
  final SubScores subScores;
  final String rationale;

  Scoring({
    required this.compositeScore,
    required this.label,
    required this.subScores,
    required this.rationale,
  });

  factory Scoring.fromJson(Map<String, dynamic> j) => Scoring(
    compositeScore: (j['composite_score'] as num).toInt(),
    label: LabelX.fromString(j['label'] as String?),
    subScores: SubScores.fromJson(j['sub_scores'] as Map<String, dynamic>),
    rationale: j['rationale'] as String? ?? '',
  );
}

class FireSlot {
  final int leadMinutes;
  final int fireAtSimMs;
  final int? firedAtSimMs;

  FireSlot({
    required this.leadMinutes,
    required this.fireAtSimMs,
    required this.firedAtSimMs,
  });

  factory FireSlot.fromJson(Map<String, dynamic> j) => FireSlot(
    leadMinutes: (j['leadMinutes'] as num).toInt(),
    fireAtSimMs: (j['fireAtSimMs'] as num).toInt(),
    firedAtSimMs: (j['firedAtSimMs'] as num?)?.toInt(),
  );
}

enum ScoringState { pending, ok, failed }

ScoringState _scoringStateFromString(String? s) {
  switch (s) {
    case 'ok':
      return ScoringState.ok;
    case 'failed':
      return ScoringState.failed;
    default:
      return ScoringState.pending;
  }
}

enum RequestStatus { active, fulfilled }

RequestStatus _statusFromString(String? s) =>
    s == 'fulfilled' ? RequestStatus.fulfilled : RequestStatus.active;

enum OwnerDepartment { housekeeping, frontOffice, fb, maintenance }

extension OwnerDepartmentX on OwnerDepartment {
  String get text {
    switch (this) {
      case OwnerDepartment.housekeeping:
        return 'Housekeeping';
      case OwnerDepartment.frontOffice:
        return 'Front Office';
      case OwnerDepartment.fb:
        return 'F&B';
      case OwnerDepartment.maintenance:
        return 'Maintenance';
    }
  }

  static OwnerDepartment? fromString(String? s) {
    switch (s) {
      case 'Housekeeping':
        return OwnerDepartment.housekeeping;
      case 'Front Office':
        return OwnerDepartment.frontOffice;
      case 'F&B':
        return OwnerDepartment.fb;
      case 'Maintenance':
        return OwnerDepartment.maintenance;
      default:
        return null;
    }
  }
}

class GuestRequest {
  final String id;
  final String room;
  final String arrivalToday; // "HH:MM"
  final int arrivalEpochMs;
  final String text;
  final int createdAtSimMs;
  final RequestStatus status;
  final OwnerDepartment? ownerDepartment;
  final int? assignedAtSimMs;
  final int? acknowledgedAtSimMs;
  final Scoring? scoring;
  final ScoringState scoringState;
  final List<FireSlot> fires;
  final int? assignmentNotificationFiredAtSimMs;
  final int? finalReminderFiredAtSimMs;

  GuestRequest({
    required this.id,
    required this.room,
    required this.arrivalToday,
    required this.arrivalEpochMs,
    required this.text,
    required this.createdAtSimMs,
    required this.status,
    required this.ownerDepartment,
    required this.assignedAtSimMs,
    required this.acknowledgedAtSimMs,
    required this.scoring,
    required this.scoringState,
    required this.fires,
    required this.assignmentNotificationFiredAtSimMs,
    required this.finalReminderFiredAtSimMs,
  });

  Label get effectiveLabel => scoring?.label ?? Label.unscored;

  bool get isAssigned => ownerDepartment != null;
  bool get isAcknowledged => acknowledgedAtSimMs != null;
  bool get canAcknowledge => status == RequestStatus.active && isAssigned;
  bool get canFulfill => status == RequestStatus.active && isAcknowledged;

  factory GuestRequest.fromJson(Map<String, dynamic> j) => GuestRequest(
    id: j['id'] as String,
    room: j['room'] as String,
    arrivalToday: j['arrivalToday'] as String,
    arrivalEpochMs: (j['arrivalEpochMs'] as num).toInt(),
    text: j['text'] as String,
    createdAtSimMs: (j['createdAtSimMs'] as num).toInt(),
    status: _statusFromString(j['status'] as String?),
    ownerDepartment: OwnerDepartmentX.fromString(
      j['ownerDepartment'] as String?,
    ),
    assignedAtSimMs: (j['assignedAtSimMs'] as num?)?.toInt(),
    acknowledgedAtSimMs: (j['acknowledgedAtSimMs'] as num?)?.toInt(),
    scoring: j['scoring'] == null
        ? null
        : Scoring.fromJson(j['scoring'] as Map<String, dynamic>),
    scoringState: _scoringStateFromString(j['scoringState'] as String?),
    fires: (j['fires'] as List<dynamic>? ?? const [])
        .map((e) => FireSlot.fromJson(e as Map<String, dynamic>))
        .toList(),
    assignmentNotificationFiredAtSimMs:
        (j['assignmentNotificationFiredAtSimMs'] as num?)?.toInt(),
    finalReminderFiredAtSimMs: (j['finalReminderFiredAtSimMs'] as num?)
        ?.toInt(),
  );
}

class SimState {
  final int simNowMs;
  final String simNowHhmm;
  final bool paused;

  SimState({
    required this.simNowMs,
    required this.simNowHhmm,
    required this.paused,
  });

  factory SimState.fromJson(Map<String, dynamic> j) => SimState(
    simNowMs: (j['simNowMs'] as num).toInt(),
    simNowHhmm: (j['simNowHHMM'] as String?) ?? '00:00',
    paused: j['paused'] as bool? ?? true,
  );
}
