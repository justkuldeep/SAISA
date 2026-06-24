import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';

/// Model for a single subject risk entry.
class SubjectRisk {
  final String subject;
  final String classType;
  final int present;
  final int total;
  final int currentPct;
  final int canMiss;
  final int mustAttend;
  final int predictedPctAfterOneMore;
  final String riskLevel; // safe | caution | warning | critical

  const SubjectRisk({
    required this.subject,
    required this.classType,
    required this.present,
    required this.total,
    required this.currentPct,
    required this.canMiss,
    required this.mustAttend,
    required this.predictedPctAfterOneMore,
    required this.riskLevel,
  });

  factory SubjectRisk.fromJson(Map<String, dynamic> j) => SubjectRisk(
        subject: j['subject']?.toString() ?? '',
        classType: j['classType']?.toString() ?? 'theory',
        present: (j['present'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
        currentPct: (j['currentPct'] as num?)?.toInt() ?? 0,
        canMiss: (j['canMiss'] as num?)?.toInt() ?? 0,
        mustAttend: (j['mustAttend'] as num?)?.toInt() ?? 0,
        predictedPctAfterOneMore:
            (j['predictedPctAfterOneMore'] as num?)?.toInt() ?? 0,
        riskLevel: j['riskLevel']?.toString() ?? 'safe',
      );
}

/// Model for a student risk entry.
class StudentRisk {
  final String id;
  final String name;
  final String? enrollmentNumber;
  final int? semester;
  final String overallRiskLevel;
  final List<SubjectRisk> atRiskSubjects;

  const StudentRisk({
    required this.id,
    required this.name,
    this.enrollmentNumber,
    this.semester,
    required this.overallRiskLevel,
    required this.atRiskSubjects,
  });

  factory StudentRisk.fromJson(Map<String, dynamic> j) {
    final studentMap = j['student'] as Map<String, dynamic>? ?? {};
    final rawAtRisk = j['atRiskSubjects'] as List? ?? [];
    return StudentRisk(
      id: studentMap['_id']?.toString() ?? '',
      name: studentMap['name']?.toString() ?? '',
      enrollmentNumber: studentMap['enrollmentNumber']?.toString(),
      semester: (studentMap['semester'] as num?)?.toInt(),
      overallRiskLevel: j['overallRiskLevel']?.toString() ?? 'safe',
      atRiskSubjects: rawAtRisk
          .map((s) => SubjectRisk.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
    );
  }
}

/// Summary counts returned with the risk report.
class RiskSummary {
  final int total;
  final int critical;
  final int warning;
  final int caution;
  final int safe;

  const RiskSummary({
    required this.total,
    required this.critical,
    required this.warning,
    required this.caution,
    required this.safe,
  });

  factory RiskSummary.fromJson(Map<String, dynamic> j) => RiskSummary(
        total: (j['total'] as num?)?.toInt() ?? 0,
        critical: (j['critical'] as num?)?.toInt() ?? 0,
        warning: (j['warning'] as num?)?.toInt() ?? 0,
        caution: (j['caution'] as num?)?.toInt() ?? 0,
        safe: (j['safe'] as num?)?.toInt() ?? 0,
      );
}

/// Full risk report.
class RiskReport {
  final List<StudentRisk> students;
  final RiskSummary summary;

  const RiskReport({required this.students, required this.summary});
}

/// Model for a single event anomaly.
class EventAnomaly {
  final String eventId;
  final String eventTitle;
  final String eventStatus;
  final DateTime? eventDate;
  final String faculty;
  final int attendancePct;
  final int cohortAvgPct;
  final double zScore;
  final List<String> reasons;
  final String severity; // medium | high
  final int pendingVerifications;
  final int totalParticipants;

  const EventAnomaly({
    required this.eventId,
    required this.eventTitle,
    required this.eventStatus,
    this.eventDate,
    required this.faculty,
    required this.attendancePct,
    required this.cohortAvgPct,
    required this.zScore,
    required this.reasons,
    required this.severity,
    required this.pendingVerifications,
    required this.totalParticipants,
  });

  factory EventAnomaly.fromJson(Map<String, dynamic> j) {
    final eventMap = j['event'] as Map<String, dynamic>? ?? {};
    final rawReasons = j['reasons'] as List? ?? [];
    return EventAnomaly(
      eventId: eventMap['_id']?.toString() ?? '',
      eventTitle: eventMap['title']?.toString() ?? '',
      eventStatus: eventMap['status']?.toString() ?? '',
      eventDate: eventMap['date'] != null
          ? DateTime.tryParse(eventMap['date'].toString())
          : null,
      faculty: eventMap['faculty']?.toString() ?? '',
      attendancePct: (j['attendancePct'] as num?)?.toInt() ?? 0,
      cohortAvgPct: (j['cohortAvgPct'] as num?)?.toInt() ?? 0,
      zScore: (j['zScore'] as num?)?.toDouble() ?? 0.0,
      reasons: rawReasons.map((r) => r.toString()).toList(),
      severity: j['severity']?.toString() ?? 'medium',
      pendingVerifications: (j['pendingVerifications'] as num?)?.toInt() ?? 0,
      totalParticipants: (j['totalParticipants'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Anomaly detection result.
class AnomalyResult {
  final List<EventAnomaly> anomalies;
  final int cohortAvgPct;
  final int totalAnalyzed;

  const AnomalyResult({
    required this.anomalies,
    required this.cohortAvgPct,
    required this.totalAnalyzed,
  });
}

// ── Service ───────────────────────────────────────────────────────────────────

class InsightsService {
  final _api = ApiClient();

  /// GET /insights/risk-report
  Future<RiskReport> getRiskReport() async {
    try {
      final res = await _api.get('/insights/risk-report');
      final data = res.data['data'] as Map<String, dynamic>;
      final rawStudents = data['students'] as List? ?? [];
      return RiskReport(
        students: rawStudents
            .map((s) => StudentRisk.fromJson(Map<String, dynamic>.from(s)))
            .toList(),
        summary: RiskSummary.fromJson(
            Map<String, dynamic>.from(data['summary'] ?? {})),
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load risk report: $e');
    }
  }

  /// GET /insights/anomalies
  Future<AnomalyResult> getAnomalies() async {
    try {
      final res = await _api.get('/insights/anomalies');
      final data = res.data['data'] as Map<String, dynamic>;
      final rawAnomalies = data['anomalies'] as List? ?? [];
      return AnomalyResult(
        anomalies: rawAnomalies
            .map((a) => EventAnomaly.fromJson(Map<String, dynamic>.from(a)))
            .toList(),
        cohortAvgPct: (data['cohortAvgPct'] as num?)?.toInt() ?? 0,
        totalAnalyzed: (data['totalAnalyzed'] as num?)?.toInt() ?? 0,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load anomalies: $e');
    }
  }

  /// POST /insights/run-risk-job — manually trigger risk scan
  Future<int> triggerRiskJob() async {
    try {
      final res = await _api.post('/insights/run-risk-job');
      return (res.data['data']['notified'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// POST /insights/run-anomaly-job — manually trigger anomaly scan
  Future<int> triggerAnomalyJob() async {
    try {
      final res = await _api.post('/insights/run-anomaly-job');
      return (res.data['data']['notified'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
