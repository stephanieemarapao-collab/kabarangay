/// Predefined, ready-to-use formats for each kind of barangay document.
///
/// A template is a set of named text fields (header, title, resident
/// details, body, purpose, dates, signatory...). The app lays them out on a
/// printable page; each kind has its own layout and its own wording.
///
/// Body text may contain placeholders that the page fills in from the other
/// fields, so correcting a resident's name once updates every mention:
/// {name} {age} {birthdate} {address} {purok} {purpose} {date} {day}
/// {validUntil} {controlNo}
library;

import '../http/api.dart';

/// Layouts the app knows how to draw.
const templateKeys = {
  'clearance': 'Barangay Clearance',
  'residency': 'Certificate of Residency',
  'indigency': 'Certificate of Indigency',
  'barangay_id': 'Barangay ID',
  'certification': 'Barangay Certification',
};

const paperSizes = {'letter', 'a4', 'legal'};

/// Every field a document may have, with its maximum length.
const _fieldLimits = {
  'paperSize': 10,
  'headerCountry': 120,
  'headerProvince': 120,
  'headerMunicipality': 120,
  'headerBarangay': 120,
  'headerOffice': 120,
  'title': 120,
  'salutation': 120,
  'controlNo': 60,
  'residentName': 150,
  'residentAddress': 300,
  'residentPurok': 100,
  'residentBirthDate': 10,
  'residentAge': 10,
  'residentContact': 60,
  'emergencyContact': 200,
  'body': 6000,
  'purpose': 300,
  'purposeText': 2000,
  'issuedText': 1000,
  'issueDate': 10,
  'validUntil': 10,
  'signatoryName': 150,
  'signatoryTitle': 150,
  'footerNote': 500,
};

const _dateFields = {'residentBirthDate', 'issueDate', 'validUntil'};
final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Picks the layout for a document type by its name; anything unknown gets
/// a general certification.
String templateKeyFor(String typeName) {
  final n = typeName.toLowerCase();
  if (n.contains('clearance')) return 'clearance';
  if (n.contains('residen')) return 'residency';
  if (n.contains('indigen')) return 'indigency';
  if (RegExp(r'\bid\b').hasMatch(n) || n.contains('identification')) {
    return 'barangay_id';
  }
  return 'certification';
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Today's date in the Philippines (UTC+8), whatever the server's zone.
DateTime _todayPh() {
  final n = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(n.year, n.month, n.day);
}

DateTime _addMonths(DateTime d, int months) {
  final m = d.month - 1 + months;
  final y = d.year + m ~/ 12;
  final month = m % 12 + 1;
  final last = DateTime(y, month + 1, 0).day;
  return DateTime(y, month, d.day > last ? last : d.day);
}

int? _age(DateTime? birth, DateTime today) {
  if (birth == null) return null;
  var a = today.year - birth.year;
  if (today.month < birth.month ||
      (today.month == birth.month && today.day < birth.day)) {
    a--;
  }
  return a < 0 ? null : a;
}

/// Data about the request used to fill a template.
class TemplateInput {
  TemplateInput({
    required this.typeName,
    required this.referenceNo,
    required this.residentName,
    required this.purpose,
    this.purok,
    this.addressLine,
    this.birthDate,
    this.mobileNumber,
    this.punongBarangay,
  });

  final String typeName;
  final String referenceNo;
  final String residentName;
  final String purpose;
  final String? purok;
  final String? addressLine;
  final DateTime? birthDate;
  final String? mobileNumber;
  final String? punongBarangay;
}

/// The ready-to-use document for [key], filled from the request.
Map<String, String> defaultDocument(String key, TemplateInput i) {
  final today = _todayPh();
  final age = _age(i.birthDate, today);
  final purok = i.purok?.trim() ?? '';
  final address = [
    if (i.addressLine?.trim().isNotEmpty ?? false) i.addressLine!.trim(),
    if (purok.isNotEmpty && !(i.addressLine ?? '').toLowerCase().contains(purok.toLowerCase()))
      purok,
    'Barangay San Andres',
    'Panaon, Misamis Occidental',
  ].join(', ');
  final ageClause = age == null ? '' : ', {age} years old';

  final common = <String, String>{
    'paperSize': 'letter',
    'headerCountry': 'Republic of the Philippines',
    'headerProvince': 'Province of Misamis Occidental',
    'headerMunicipality': 'Municipality of Panaon',
    'headerBarangay': 'BARANGAY SAN ANDRES',
    'headerOffice': 'OFFICE OF THE PUNONG BARANGAY',
    'salutation': 'TO WHOM IT MAY CONCERN:',
    'controlNo': i.referenceNo,
    'residentName': i.residentName.toUpperCase(),
    'residentAddress': address,
    'residentPurok': purok,
    'residentBirthDate': i.birthDate == null ? '' : _iso(i.birthDate!),
    'residentAge': age?.toString() ?? '',
    'residentContact': '',
    'emergencyContact': '',
    'purpose': i.purpose,
    'issueDate': _iso(today),
    'validUntil': '',
    'signatoryName': (i.punongBarangay ?? '').toUpperCase(),
    'signatoryTitle': 'Punong Barangay',
    'issuedText':
        'Issued this {day} at Barangay San Andres, Panaon, Misamis Occidental, Philippines.',
    'footerNote': 'Not valid without the official dry seal of the barangay.',
  };

  switch (key) {
    case 'clearance':
      return {
        ...common,
        'title': 'BARANGAY CLEARANCE',
        'validUntil': _iso(_addMonths(today, 6)),
        'body': 'This is to certify that {name}$ageClause, a resident of '
            '{address}, is personally known to this office and is a law-abiding member of '
            'this community.\n\n'
            'This further certifies that, based on the records of this office, the '
            'above-named person has NO DEROGATORY RECORD and has no pending case or '
            'complaint filed before the Lupong Tagapamayapa of this barangay as of '
            'this date.',
        'purposeText': 'This clearance is issued upon the request of the above-named '
            'person for the following purpose: {purpose}.',
        'footerNote': 'Valid until {validUntil}. Not valid without the official dry seal '
            'of the barangay.',
      };
    case 'residency':
      return {
        ...common,
        'title': 'CERTIFICATE OF RESIDENCY',
        'body': 'This is to certify that {name}$ageClause, is a bona fide resident of '
            '{address}.\n\n'
            'Based on the records of this barangay, the above-named person is a '
            'registered resident of this barangay and actually resides at the said '
            'address.',
        'purposeText': 'This certification is issued upon the request of the above-named '
            'person in connection with: {purpose}, and for whatever legal purpose it '
            'may serve.',
      };
    case 'indigency':
      return {
        ...common,
        'title': 'CERTIFICATE OF INDIGENCY',
        'body': 'This is to certify that {name}$ageClause, a resident of {address}, '
            'belongs to an indigent family of this barangay.\n\n'
            'This further certifies that the said person and the family have no '
            'regular source of income sufficient to meet their basic needs and are '
            'in need of financial, medical or other forms of assistance.',
        'purposeText': 'This certification is issued upon the request of the above-named '
            'person to support an application for: {purpose}.',
      };
    case 'barangay_id':
      return {
        ...common,
        'title': 'BARANGAY IDENTIFICATION CARD',
        'validUntil': _iso(_addMonths(today, 12)),
        'residentContact': i.mobileNumber ?? '',
        'body': 'The bearer of this card is a bona fide resident of Barangay San Andres, '
            'Panaon, Misamis Occidental. If found, please return to the Barangay Hall.',
        'purposeText': 'Issued for: {purpose}',
        'issuedText': 'Date issued: {date}',
        'footerNote': 'Valid until {validUntil}',
      };
    default:
      return {
        ...common,
        'title': i.typeName.toUpperCase(),
        'body': 'This is to certify that {name}$ageClause, is a resident of {address}.\n\n'
            'This certification is based on the records available in this office.',
        'purposeText': 'This certification is issued upon the request of the above-named '
            'person for the following purpose: {purpose}, and for whatever legal purpose '
            'it may serve.',
      };
  }
}

/// Checks a document sent by the app; returns the clean field map.
Map<String, String> validateDocument(Object? v) {
  if (v is! Map) throw ApiError.badRequest('content must be an object.');
  final out = <String, String>{};
  final errors = <String, String>{};
  for (final e in v.entries) {
    final k = e.key.toString();
    final limit = _fieldLimits[k];
    if (limit == null) {
      errors[k] = 'Unknown field.';
      continue;
    }
    final val = e.value;
    if (val is! String) {
      errors[k] = 'Must be text.';
      continue;
    }
    final t = val.replaceAll('\r\n', '\n');
    if (t.length > limit) {
      errors[k] = 'Must be at most $limit characters.';
    } else if (_dateFields.contains(k) && t.isNotEmpty && !_isoDate.hasMatch(t)) {
      errors[k] = 'Use a valid date.';
    } else {
      out[k] = t;
    }
  }
  if (!paperSizes.contains(out['paperSize'])) {
    errors['paperSize'] = 'Choose Letter, A4 or Legal.';
  }
  if ((out['title'] ?? '').trim().isEmpty) errors['title'] = 'Enter the document title.';
  if ((out['residentName'] ?? '').trim().isEmpty) {
    errors['residentName'] = "Enter the resident's name.";
  }
  if ((out['issueDate'] ?? '').isEmpty) errors['issueDate'] = 'Choose the date of issuance.';
  if (errors.isNotEmpty) {
    throw ApiError(422, 'Please correct the highlighted fields.', fields: errors);
  }
  return out;
}
