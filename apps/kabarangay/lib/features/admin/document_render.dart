/// Turns a prepared barangay document (its template key + text fields) into
/// a printable HTML page. The same HTML is used for the live preview, the
/// full preview and printing, so what is printed matches what is shown.
library;

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December'
];

DateTime? _date(String? iso) =>
    (iso == null || iso.isEmpty) ? null : DateTime.tryParse(iso);

/// "December 7, 2026"
String longDate(String? iso) {
  final d = _date(iso);
  return d == null ? '' : '${_months[d.month - 1]} ${d.day}, ${d.year}';
}

String _ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return '$n${switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' }}';
}

/// "7th day of December, 2026"
String dayPhrase(String? iso) {
  final d = _date(iso);
  return d == null ? '' : '${_ordinal(d.day)} day of ${_months[d.month - 1]}, ${d.year}';
}

/// Paper sizes offered for printing: CSS size and a label.
const paperOptions = {
  'letter': ('8.5in 11in', 'Letter (8.5 × 11 in)'),
  'a4': ('210mm 297mm', 'A4 (210 × 297 mm)'),
  'legal': ('8.5in 13in', 'Legal / long (8.5 × 13 in)'),
};

/// Placeholders that body text may use, and what they stand for.
const documentPlaceholders = {
  '{name}': "Resident's name",
  '{age}': 'Age',
  '{birthdate}': 'Date of birth',
  '{address}': 'Address',
  '{purok}': 'Purok',
  '{purpose}': 'Purpose',
  '{date}': 'Date of issuance',
  '{day}': '“7th day of December, 2026”',
  '{validUntil}': 'Valid until',
  '{controlNo}': 'Control / reference no.',
};

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

class _Doc {
  _Doc(this.c);
  final Map<String, String> c;

  String v(String k) => c[k] ?? '';
  String e(String k) => _esc(v(k));

  /// Escapes [text], fills placeholders, and keeps line breaks.
  String fill(String text, {bool boldName = true}) {
    final tokens = {
      'name': boldName ? '<strong>${e('residentName')}</strong>' : e('residentName'),
      'age': e('residentAge'),
      'birthdate': _esc(longDate(v('residentBirthDate'))),
      'address': e('residentAddress'),
      'purok': e('residentPurok'),
      'purpose': '<strong>${e('purpose')}</strong>',
      'date': _esc(longDate(v('issueDate'))),
      'day': _esc(dayPhrase(v('issueDate'))),
      'validUntil': _esc(longDate(v('validUntil'))),
      'controlNo': e('controlNo'),
    };
    return _esc(text).replaceAllMapped(RegExp(r'\{(\w+)\}'),
        (m) => tokens[m[1]] ?? m[0]!).replaceAll('\n', '<br>');
  }

  /// Paragraphs separated by blank lines.
  String paras(String k, {String cls = ''}) => v(k)
      .split(RegExp(r'\n\s*\n'))
      .where((p) => p.trim().isNotEmpty)
      .map((p) => '<p class="$cls">${fill(p.trim())}</p>')
      .join();
}

/// The barangay seal drawn as SVG so it prints sharply at any size.
String _seal(double size) => '''
<svg class="seal" width="$size" height="$size" viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg" aria-label="Barangay seal">
  <defs><path id="ring" d="M60,60 m-44,0 a44,44 0 1,1 88,0 a44,44 0 1,1 -88,0"/></defs>
  <circle cx="60" cy="60" r="58" fill="#fff" stroke="#0B8A7E" stroke-width="3"/>
  <circle cx="60" cy="60" r="36" fill="#0FA99A"/>
  <circle cx="60" cy="60" r="52" fill="none" stroke="#0B8A7E" stroke-width="0.8"/>
  <text font-family="Georgia, serif" font-size="9.2" font-weight="700" fill="#0B1F3A" letter-spacing="0.6">
    <textPath href="#ring" startOffset="0">BARANGAY SAN ANDRES ★ PANAON, MIS. OCC. ★</textPath>
  </text>
  <path d="M60 36 L79 44 V57 C79 69 71 79 60 84 C49 79 41 69 41 57 V44 Z" fill="#fff"/>
  <path d="M60 49 L71 59 H68 V70 H63 V63 H57 V70 H52 V59 H49 Z" fill="#0FA99A"/>
</svg>''';

String _header(_Doc d, {double seal = 92}) => '''
<header class="head">
  ${_seal(seal)}
  <div class="head-text">
    <div>${d.e('headerCountry')}</div>
    <div>${d.e('headerProvince')}</div>
    <div>${d.e('headerMunicipality')}</div>
    <div class="brgy">${d.e('headerBarangay')}</div>
    <div class="office">${d.e('headerOffice')}</div>
  </div>
  <div class="seal-space" style="width:${seal}px"></div>
</header>''';

String _signatory(_Doc d) => '''
<div class="signatory">
  <div class="sig-space"></div>
  <div class="sig-name">${d.e('signatoryName').isEmpty ? '&nbsp;' : d.e('signatoryName')}</div>
  <div class="sig-title">${d.e('signatoryTitle')}</div>
</div>''';

String _footer(_Doc d) => '''
<footer class="foot">
  ${d.v('controlNo').isEmpty ? '' : '<span>Control No.: ${d.e('controlNo')}</span>'}
  ${d.v('footerNote').isEmpty ? '' : '<span class="note">${d.fill(d.v('footerNote'), boldName: false)}</span>'}
</footer>''';

String _salutation(_Doc d) =>
    d.v('salutation').isEmpty ? '' : '<p class="salutation">${d.e('salutation')}</p>';

String _certificate(_Doc d, String variant) => '''
<div class="cert $variant">
  ${_header(d)}
  <div class="rule"></div>
  <h1 class="title">${d.e('title')}</h1>
  ${_salutation(d)}
  <div class="body">${d.paras('body')}${d.paras('purposeText')}${d.paras('issuedText')}</div>
  <div class="sign-row">${_signatory(d)}</div>
  ${_footer(d)}
</div>''';

String _clearance(_Doc d) {
  String row(String label, String value) => value.isEmpty
      ? ''
      : '<tr><th>$label</th><td>$value</td></tr>';
  return '''
<div class="cert clearance">
  ${_header(d)}
  <div class="rule"></div>
  <h1 class="title band">${d.e('title')}</h1>
  ${_salutation(d)}
  <div class="body">${d.paras('body')}</div>
  <table class="info">
    ${row('Name', '<strong>${d.e('residentName')}</strong>')}
    ${row('Address', d.e('residentAddress'))}
    ${row('Date of Birth', _esc(longDate(d.v('residentBirthDate'))))}
    ${row('Age', d.e('residentAge'))}
    ${row('Purpose', d.e('purpose'))}
    ${row('Valid Until', _esc(longDate(d.v('validUntil'))))}
  </table>
  <div class="body">${d.paras('purposeText')}${d.paras('issuedText')}</div>
  <div class="sign-row two">
    <div class="applicant">
      <div class="thumb">Right Thumbmark</div>
      <div class="sig-line">Signature of Applicant</div>
    </div>
    ${_signatory(d)}
  </div>
  ${_footer(d)}
</div>''';
}

String _idCards(_Doc d) => '''
<div class="idsheet">
  <div class="card front">
    <div class="card-head">
      ${_seal(30)}
      <div>
        <div class="tiny">${d.e('headerCountry')}</div>
        <div class="brgy-sm">${d.e('headerBarangay')}</div>
        <div class="tiny">${d.e('headerMunicipality')}, ${d.e('headerProvince').replaceFirst('Province of ', '')}</div>
      </div>
    </div>
    <div class="card-title">${d.e('title')}</div>
    <div class="card-main">
      <div class="photo">1×1<br>PHOTO</div>
      <div class="card-info">
        <div class="lbl">Name</div><div class="val name">${d.e('residentName')}</div>
        <div class="lbl">Address</div><div class="val">${d.e('residentAddress')}</div>
        <div class="pair">
          <div><div class="lbl">Date of Birth</div><div class="val">${_esc(longDate(d.v('residentBirthDate')))}&nbsp;</div></div>
          <div><div class="lbl">ID No.</div><div class="val">${d.e('controlNo')}</div></div>
        </div>
      </div>
    </div>
  </div>
  <div class="card back">
    <p class="card-text">${d.fill(d.v('body'), boldName: false)}</p>
    <p class="card-text">${d.fill(d.v('purposeText'), boldName: false)}</p>
    ${d.v('emergencyContact').isEmpty && d.v('residentContact').isEmpty ? '' : '''
    <div class="lbl">In case of emergency, contact</div>
    <div class="val">${d.v('emergencyContact').isEmpty ? d.e('residentContact') : d.e('emergencyContact')}</div>'''}
    <div class="card-dates">
      <span>${d.fill(d.v('issuedText'), boldName: false)}</span>
      <span>${d.fill(d.v('footerNote'), boldName: false)}</span>
    </div>
    <div class="card-sign">
      <div class="sig-line-sm"></div>
      <div class="val name">${d.e('signatoryName')}</div>
      <div class="lbl">${d.e('signatoryTitle')}</div>
    </div>
  </div>
</div>''';

const _css = r'''
*{box-sizing:border-box}
html,body{margin:0;padding:0}
body{font-family:"Times New Roman",Times,Georgia,serif;color:#111;-webkit-print-color-adjust:exact;print-color-adjust:exact}
body.screen{background:#dfe3e8;padding:24px 0}
.sheet{background:#fff;margin:0 auto;width:var(--w);min-height:var(--h);padding:0.7in 0.9in 0.6in;position:relative}
body.screen .sheet{box-shadow:0 2px 10px rgba(16,36,62,.18),0 0 0 1px rgba(16,36,62,.06)}
.head{display:flex;align-items:center;justify-content:space-between;gap:12px}
.head-text{flex:1;text-align:center;font-size:11.5pt;line-height:1.3}
.head-text .brgy{font-size:15pt;font-weight:700;letter-spacing:.5px;margin-top:2px}
.head-text .office{font-size:10.5pt;font-weight:700;letter-spacing:1px;color:#0B8A7E;margin-top:2px}
.seal{flex:none;display:block}
.seal-space{flex:none}
.rule{border-top:2.5px solid #0B1F3A;border-bottom:1px solid #0B1F3A;height:4px;margin:12px 0 22px}
.title{text-align:center;font-size:20pt;letter-spacing:2px;margin:6px 0 24px;font-weight:700}
.title.band{background:#0B8A7E;color:#fff;padding:6px 0;letter-spacing:3px}
.residency .title,.certification .title{text-decoration:underline;text-underline-offset:6px}
.indigency .title{border-top:1px solid #111;border-bottom:1px solid #111;padding:6px 0;margin-left:15%;margin-right:15%}
.salutation{font-weight:700;margin:0 0 14px;font-size:12pt}
.body p{font-size:12pt;line-height:1.75;text-align:justify;text-indent:0.5in;margin:0 0 12px}
.info{border-collapse:collapse;margin:4px 0 18px;width:100%;font-size:11.5pt}
.info th{text-align:left;width:28%;padding:5px 10px;background:#eef7f6;border:1px solid #9fb3c0;font-weight:700}
.info td{padding:5px 10px;border:1px solid #9fb3c0}
.sign-row{display:flex;justify-content:flex-end;margin-top:36px;break-inside:avoid;page-break-inside:avoid}
.sign-row.two{justify-content:space-between;align-items:flex-end}
.signatory{text-align:center;min-width:2.8in}
.sig-space{height:44px}
.sig-name{font-weight:700;font-size:12.5pt;border-bottom:1px solid #111;padding-bottom:2px;text-transform:uppercase}
.sig-title{font-size:11pt;margin-top:3px}
.applicant{text-align:center;width:2.2in}
.thumb{width:1in;height:1.1in;border:1px solid #111;margin:0 auto 12px;font-size:8pt;display:flex;align-items:flex-end;justify-content:center;padding-bottom:4px;color:#444}
.sig-line{border-top:1px solid #111;padding-top:3px;font-size:10pt}
.foot{margin-top:40px;font-size:9.5pt;color:#333;display:flex;justify-content:space-between;gap:16px;border-top:1px solid #9fb3c0;padding-top:6px;break-inside:avoid}
.foot .note{font-style:italic;text-align:right}
/* Barangay ID: two cards at true size (CR80, 3.375 × 2.125 in), cut along the dashed edge. */
.idsheet{display:flex;gap:0.35in;flex-wrap:wrap;justify-content:center;padding-top:0.2in}
.card{width:3.375in;height:2.125in;border:1px dashed #777;border-radius:6px;padding:7px 9px;overflow:hidden;font-family:Arial,Helvetica,sans-serif;font-size:7pt;line-height:1.25;position:relative;background:#fff}
.card.front{background:linear-gradient(180deg,#e7f7f5 0,#fff 45%)}
.card-head{display:flex;gap:6px;align-items:center}
.card-head .tiny{font-size:5.6pt}
.brgy-sm{font-size:8.5pt;font-weight:700;color:#0B1F3A}
.card-title{background:#0B8A7E;color:#fff;text-align:center;font-weight:700;font-size:6.8pt;letter-spacing:.6px;padding:2px 0;margin:4px 0 5px;border-radius:2px}
.card-main{display:flex;gap:7px}
.photo{flex:none;width:0.85in;height:0.95in;border:1px solid #555;display:flex;align-items:center;justify-content:center;text-align:center;font-size:6pt;color:#555}
.card-info{flex:1;min-width:0}
.lbl{font-size:5.4pt;color:#555;text-transform:uppercase;letter-spacing:.3px}
.val{font-size:7pt;font-weight:700;margin-bottom:3px;overflow-wrap:anywhere}
.val.name{font-size:8pt}
.pair{display:flex;gap:8px}
.card-text{margin:0 0 4px;font-size:6.4pt;text-align:justify}
.card-dates{display:flex;justify-content:space-between;font-size:6.2pt;margin-top:3px}
.card-sign{position:absolute;left:0;right:0;bottom:6px;text-align:center}
.sig-line-sm{width:1.6in;margin:0 auto 1px;height:14px;border-bottom:1px solid #111}
@media print{
  body.screen{background:#fff;padding:0}
  /* margin:0 keeps the browser's date/URL header off the page; the sheet's
     own padding is the margin, repeated if a long text needs a second page. */
  .sheet{margin:0;box-shadow:none!important;min-height:0;zoom:1!important;
         -webkit-box-decoration-break:clone;box-decoration-break:clone}
}
''';

/// Builds the full page. [screen] adds the grey desk and fit-to-width
/// scaling used on screen; printing always uses the real page size.
String renderDocumentHtml(String templateKey, Map<String, String> content,
    {bool screen = true}) {
  final d = _Doc(content);
  final paper = paperOptions[d.v('paperSize')] ?? paperOptions['letter']!;
  final dims = paper.$1.split(' ');
  final inner = switch (templateKey) {
    'clearance' => _clearance(d),
    'barangay_id' => _idCards(d),
    'residency' => _certificate(d, 'residency'),
    'indigency' => _certificate(d, 'indigency'),
    _ => _certificate(d, 'certification'),
  };
  // Fit the page to the frame's width on screen (never enlarged).
  const fit = '''
<script>
(function(){
  function fit(){
    var s=document.querySelector('.sheet'); if(!s) return;
    s.style.zoom=1;
    var z=Math.min(1,(window.innerWidth-24)/s.offsetWidth);
    s.style.zoom=z>0?z:1;
  }
  window.addEventListener('resize',fit); window.addEventListener('load',fit); fit();
  window.addEventListener('beforeprint',function(){var s=document.querySelector('.sheet'); if(s) s.style.zoom=1;});
  window.addEventListener('afterprint',fit);
})();
</script>''';
  return '''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${d.e('title')} – ${d.e('residentName')}</title>
<style>
@page{size:${paper.$1};margin:0}
:root{--w:${dims[0]};--h:${dims[1]}}
$_css
</style></head>
<body class="${screen ? 'screen' : ''}">
<div class="sheet $templateKey">$inner</div>
${screen ? fit : ''}
</body></html>''';
}
