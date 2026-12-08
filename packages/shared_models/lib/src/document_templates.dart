/// Document templates shared by the server and the app.
///
/// A template is a formatted page (HTML) with *fields*: small markers that
/// are replaced by the request's data (resident name, purpose, dates...)
/// when an official prepares a document. Officials insert fields with the
/// editor; uploaded Word files may also type them as {{Resident Name}}.
///
/// Each document type has a built-in format here, used until the barangay
/// uploads or customizes its own.
library;

/// A value that can be filled into a template.
class TemplateField {
  const TemplateField(this.key, this.label);
  final String key;
  final String label;
}

const templateFields = [
  TemplateField('residentName', 'Resident Name'),
  TemplateField('residentNameUpper', 'RESIDENT NAME (capitals)'),
  TemplateField('age', 'Age'),
  TemplateField('birthDate', 'Date of Birth'),
  TemplateField('address', 'Address'),
  TemplateField('purok', 'Purok'),
  TemplateField('mobile', 'Mobile Number'),
  TemplateField('purpose', 'Purpose'),
  TemplateField('documentType', 'Document Type'),
  TemplateField('feeAmount', 'Fee Amount'),
  TemplateField('referenceNo', 'Reference No.'),
  TemplateField('dateIssued', 'Date Issued'),
  TemplateField('dayIssued', 'Day Issued (7th day of December, 2026)'),
  TemplateField('validUntil6m', 'Valid Until (6 months)'),
  TemplateField('validUntil1y', 'Valid Until (1 year)'),
  TemplateField('punongBarangay', 'Punong Barangay Name'),
  TemplateField('secretary', 'Barangay Secretary Name'),
];

String escapeHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// The marker the editor shows for a field.
String fieldChip(String key) {
  final label = templateFields
      .firstWhere((f) => f.key == key, orElse: () => TemplateField(key, key))
      .label;
  return '<span class="kb-field" data-kb-field="$key" contenteditable="false">'
      '${escapeHtml(label)}</span>';
}

/// Picks the built-in format for a document type by its name.
String templateKeyFor(String typeName) {
  final n = typeName.toLowerCase();
  if (n.contains('clearance')) return 'clearance';
  if (n.contains('residen')) return 'residency';
  if (n.contains('indigen')) return 'indigency';
  if (RegExp(r'\bid\b').hasMatch(n) || n.contains('identification')) return 'barangay_id';
  return 'certification';
}

String _f(String key) => fieldChip(key);

/// Paragraphs; {token}s become fields.
String _paras(String text) {
  const tokens = {
    'name': '<strong>{residentNameUpper}</strong>',
    'age': '{age}',
    'address': '{address}',
    'purpose': '<strong>{purpose}</strong>',
    'day': '{dayIssued}',
  };
  return text.split('\n\n').map((p) {
    var h = escapeHtml(p);
    tokens.forEach((k, v) => h = h.replaceAll('{$k}', v));
    h = h.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => _f(m[1]!));
    return '<p class="kb-p">$h</p>';
  }).join();
}

const _seal = '''
<svg class="kb-seal" width="92" height="92" viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg" aria-label="Barangay seal">
  <defs><path id="kb-ring" d="M60,60 m-44,0 a44,44 0 1,1 88,0 a44,44 0 1,1 -88,0"/></defs>
  <circle cx="60" cy="60" r="58" fill="#fff" stroke="#0B8A7E" stroke-width="3"/>
  <circle cx="60" cy="60" r="36" fill="#0FA99A"/>
  <circle cx="60" cy="60" r="52" fill="none" stroke="#0B8A7E" stroke-width="0.8"/>
  <text font-family="Georgia, serif" font-size="9.2" font-weight="700" fill="#0B1F3A" letter-spacing="0.6">
    <textPath href="#kb-ring" startOffset="0">BARANGAY SAN ANDRES ★ PANAON, MIS. OCC. ★</textPath>
  </text>
  <path d="M60 36 L79 44 V57 C79 69 71 79 60 84 C49 79 41 69 41 57 V44 Z" fill="#fff"/>
  <path d="M60 49 L71 59 H68 V70 H63 V63 H57 V70 H52 V59 H49 Z" fill="#0FA99A"/>
</svg>''';

const _header = '''
<div class="kb-head">
  $_seal
  <div class="kb-head-text">
    <div>Republic of the Philippines</div>
    <div>Province of Misamis Occidental</div>
    <div>Municipality of Panaon</div>
    <div class="kb-brgy">BARANGAY SAN ANDRES</div>
    <div class="kb-office">OFFICE OF THE PUNONG BARANGAY</div>
  </div>
  <div class="kb-seal-space"></div>
</div>
<div class="kb-rule"></div>''';

String _signature() => '''
<div class="kb-signature">
  <div class="kb-sig-space"></div>
  <div class="kb-sig-name">${_f('punongBarangay')}</div>
  <div class="kb-sig-title">Punong Barangay</div>
</div>''';

String _footer(String note) => '''
<div class="kb-foot"><span>Control No.: ${_f('referenceNo')}</span><span class="kb-note">$note</span></div>''';

const _issued =
    'Issued this {day} at Barangay San Andres, Panaon, Misamis Occidental, Philippines.';

String _certificate(String variant, String title, String body, String purpose) => '''
$_header
<h1 class="kb-title kb-$variant">${escapeHtml(title)}</h1>
<p class="kb-salutation">TO WHOM IT MAY CONCERN:</p>
${_paras(body)}
${_paras(purpose)}
${_paras(_issued)}
<div class="kb-sign-row">${_signature()}</div>
${_footer('Not valid without the official dry seal of the barangay.')}''';

String _clearance() => '''
$_header
<h1 class="kb-title kb-band">BARANGAY CLEARANCE</h1>
<p class="kb-salutation">TO WHOM IT MAY CONCERN:</p>
${_paras('This is to certify that {name}, {age} years old, a resident of {address}, is personally known to this office and is a law-abiding member of this community.\n\n'
    'This further certifies that, based on the records of this office, the above-named person has NO DEROGATORY RECORD and has no pending case or complaint filed before the Lupong Tagapamayapa of this barangay as of this date.')}
<table class="kb-info">
  <tr><th>Name</th><td><strong>${_f('residentNameUpper')}</strong></td></tr>
  <tr><th>Address</th><td>${_f('address')}</td></tr>
  <tr><th>Date of Birth</th><td>${_f('birthDate')}</td></tr>
  <tr><th>Age</th><td>${_f('age')}</td></tr>
  <tr><th>Purpose</th><td>${_f('purpose')}</td></tr>
  <tr><th>Valid Until</th><td>${_f('validUntil6m')}</td></tr>
</table>
${_paras('This clearance is issued upon the request of the above-named person for the following purpose: {purpose}.')}
${_paras(_issued)}
<div class="kb-sign-row kb-two">
  <div class="kb-applicant"><div class="kb-thumb">Right Thumbmark</div><div class="kb-sig-line">Signature of Applicant</div></div>
  ${_signature()}
</div>
${_footer('Valid until ${_f('validUntil6m')}. Not valid without the official dry seal of the barangay.')}''';

String _idCards() => '''
<div class="kb-idsheet">
  <div class="kb-card kb-front">
    <div class="kb-card-head">${_seal.replaceFirst('width="92" height="92"', 'width="30" height="30"')}
      <div><div class="kb-tiny">Republic of the Philippines</div><div class="kb-brgy-sm">BARANGAY SAN ANDRES</div><div class="kb-tiny">Panaon, Misamis Occidental</div></div>
    </div>
    <div class="kb-card-title">BARANGAY IDENTIFICATION CARD</div>
    <div class="kb-card-main">
      <div class="kb-photo">1×1<br>PHOTO</div>
      <div class="kb-card-info">
        <div class="kb-lbl">Name</div><div class="kb-val kb-name">${_f('residentNameUpper')}</div>
        <div class="kb-lbl">Address</div><div class="kb-val">${_f('address')}</div>
        <div class="kb-lbl">Date of Birth</div><div class="kb-val">${_f('birthDate')}</div>
        <div class="kb-lbl">ID No.</div><div class="kb-val">${_f('referenceNo')}</div>
      </div>
    </div>
  </div>
  <div class="kb-card kb-back">
    <p class="kb-card-text">The bearer of this card is a bona fide resident of Barangay San Andres, Panaon, Misamis Occidental. If found, please return to the Barangay Hall.</p>
    <p class="kb-card-text">Issued for: <strong>${_f('purpose')}</strong></p>
    <div class="kb-lbl">In case of emergency, contact</div><div class="kb-val">${_f('mobile')}</div>
    <div class="kb-card-dates"><span>Date issued: ${_f('dateIssued')}</span><span>Valid until ${_f('validUntil1y')}</span></div>
    <div class="kb-card-sign"><div class="kb-sig-line-sm"></div><div class="kb-val kb-name">${_f('punongBarangay')}</div><div class="kb-lbl">Punong Barangay</div></div>
  </div>
</div>''';

const _css = r'''
.kb-wrapper{background:#dfe3e8;padding:24px 0;display:flex;flex-direction:column;align-items:center;gap:24px}
.kb-wrapper>section.kb-sheet{background:#fff;box-shadow:0 2px 10px rgba(16,36,62,.18);box-sizing:border-box;color:#111;
  font-family:"Times New Roman",Times,Georgia,serif;font-size:12pt}
.kb-sheet *{box-sizing:border-box}
.kb-head{display:flex;align-items:center;justify-content:space-between;gap:12px}
.kb-head-text{flex:1;text-align:center;font-size:11.5pt;line-height:1.3}
.kb-brgy{font-size:15pt;font-weight:700;letter-spacing:.5px;margin-top:2px}
.kb-office{font-size:10.5pt;font-weight:700;letter-spacing:1px;color:#0B8A7E;margin-top:2px}
.kb-seal{flex:none;display:block}
.kb-seal-space{flex:none;width:92px}
.kb-rule{border-top:2.5px solid #0B1F3A;border-bottom:1px solid #0B1F3A;height:4px;margin:12px 0 22px}
.kb-title{text-align:center;font-size:20pt;letter-spacing:2px;margin:6px 0 24px;font-weight:700}
.kb-title.kb-band{background:#0B8A7E;color:#fff;padding:6px 0;letter-spacing:3px}
.kb-title.kb-residency,.kb-title.kb-certification{text-decoration:underline;text-underline-offset:6px}
.kb-title.kb-indigency{border-top:1px solid #111;border-bottom:1px solid #111;padding:6px 0;margin-left:15%;margin-right:15%}
.kb-salutation{font-weight:700;margin:0 0 14px}
.kb-p{line-height:1.75;text-align:justify;text-indent:0.5in;margin:0 0 12px}
.kb-info{border-collapse:collapse;margin:4px 0 18px;width:100%;font-size:11.5pt}
.kb-info th{text-align:left;width:28%;padding:5px 10px;background:#eef7f6;border:1px solid #9fb3c0}
.kb-info td{padding:5px 10px;border:1px solid #9fb3c0}
.kb-sign-row{display:flex;justify-content:flex-end;margin-top:36px;break-inside:avoid}
.kb-sign-row.kb-two{justify-content:space-between;align-items:flex-end}
.kb-signature{text-align:center;min-width:2.8in}
.kb-sig-space{height:44px}
.kb-sig-name{font-weight:700;font-size:12.5pt;border-bottom:1px solid #111;padding-bottom:2px;text-transform:uppercase}
.kb-sig-title{font-size:11pt;margin-top:3px}
.kb-applicant{text-align:center;width:2.2in}
.kb-thumb{width:1in;height:1.1in;border:1px solid #111;margin:0 auto 12px;font-size:8pt;display:flex;align-items:flex-end;justify-content:center;padding-bottom:4px;color:#444}
.kb-sig-line{border-top:1px solid #111;padding-top:3px;font-size:10pt}
.kb-foot{margin-top:40px;font-size:9.5pt;color:#333;display:flex;justify-content:space-between;gap:16px;border-top:1px solid #9fb3c0;padding-top:6px;break-inside:avoid}
.kb-note{font-style:italic;text-align:right}
.kb-idsheet{display:flex;gap:0.35in;flex-wrap:wrap;justify-content:center;padding-top:0.2in}
.kb-card{width:3.375in;height:2.125in;border:1px dashed #777;border-radius:6px;padding:7px 9px;overflow:hidden;font-family:Arial,Helvetica,sans-serif;font-size:7pt;line-height:1.25;position:relative;background:#fff}
.kb-front{background:linear-gradient(180deg,#e7f7f5 0,#fff 45%)}
.kb-card-head{display:flex;gap:6px;align-items:center}
.kb-tiny{font-size:5.6pt}
.kb-brgy-sm{font-size:8.5pt;font-weight:700;color:#0B1F3A}
.kb-card-title{background:#0B8A7E;color:#fff;text-align:center;font-weight:700;font-size:6.8pt;letter-spacing:.6px;padding:2px 0;margin:4px 0 5px;border-radius:2px}
.kb-card-main{display:flex;gap:7px}
.kb-photo{flex:none;width:0.85in;height:0.95in;border:1px solid #555;display:flex;align-items:center;justify-content:center;text-align:center;font-size:6pt;color:#555}
.kb-card-info{flex:1;min-width:0}
.kb-lbl{font-size:5.4pt;color:#555;text-transform:uppercase;letter-spacing:.3px}
.kb-val{font-size:7pt;font-weight:700;margin-bottom:2px;overflow-wrap:anywhere}
.kb-val.kb-name{font-size:8pt}
.kb-card-text{margin:0 0 4px;font-size:6.4pt;text-align:justify}
.kb-card-dates{display:flex;justify-content:space-between;font-size:6.2pt;margin-top:3px}
.kb-card-sign{position:absolute;left:0;right:0;bottom:6px;text-align:center}
.kb-sig-line-sm{width:1.6in;margin:0 auto 1px;height:14px;border-bottom:1px solid #111}
''';

/// The built-in template for [key] as an editable page (Letter size).
String builtInTemplateHtml(String key, String typeName) {
  final inner = switch (key) {
    'clearance' => _clearance(),
    'barangay_id' => _idCards(),
    'residency' => _certificate(
        'residency',
        'CERTIFICATE OF RESIDENCY',
        'This is to certify that {name}, {age} years old, is a bona fide resident of {address}.\n\n'
            'Based on the records of this barangay, the above-named person is a registered resident of this barangay and actually resides at the said address.',
        'This certification is issued upon the request of the above-named person in connection with: {purpose}, and for whatever legal purpose it may serve.'),
    'indigency' => _certificate(
        'indigency',
        'CERTIFICATE OF INDIGENCY',
        'This is to certify that {name}, {age} years old, a resident of {address}, belongs to an indigent family of this barangay.\n\n'
            'This further certifies that the said person and the family have no regular source of income sufficient to meet their basic needs and are in need of financial, medical or other forms of assistance.',
        'This certification is issued upon the request of the above-named person to support an application for: {purpose}.'),
    _ => _certificate(
        'certification',
        typeName.toUpperCase(),
        'This is to certify that {name}, {age} years old, is a resident of {address}.\n\n'
            'This certification is based on the records available in this office.',
        'This certification is issued upon the request of the above-named person for the following purpose: {purpose}, and for whatever legal purpose it may serve.'),
  };
  return '<style>$_css</style>'
      '<div class="kb-wrapper"><section class="kb-sheet kb-$key" '
      'style="width:8.5in;min-height:11in;padding:0.7in 0.9in 0.6in">$inner</section></div>';
}
