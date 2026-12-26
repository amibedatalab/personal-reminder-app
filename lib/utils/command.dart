String speechStyle(String input) {
  final q = input.toLowerCase();
  final hindi = RegExp(
    r'[\u0900-\u097f]|\b(aaj|aj|kal|mera|meri|mere liye|mujhe|kya|hai|hain|baje|karna|karo|kardo|batao|bataiye|sunao|yaad|dilana|doodh|lana|khareedna|subah|shaam|mein|me add)\b',
  ).hasMatch(q);
  if (!hindi) return 'en-IN';
  return RegExp(
        r'\b(commitments|schedule|today|remind|call|buy|meeting|milk|work|office|attendance|mark|add|list|tasks?|to[ -]?do|reminder|please|check|email|plan|time|minutes?)\b|शेड्यूल|टास्क|मीटिंग|लिस्ट|रिमाइंडर|ऐड',
      ).hasMatch(q)
      ? 'mixed'
      : 'hi-IN';
}

String? spokenTask(String input) {
  final text = input
      .trim()
      .replaceFirst(
        RegExp(r'^(?:hey )?(?:roomi|rumi|रूमी)[, ]+', caseSensitive: false),
        '',
      )
      .replaceFirst(RegExp(r'^(please|कृपया)\s+', caseSensitive: false), '');
  const list =
      r'(?:(?:my|मेरी|meri) )?(?:to[ -]?do(?: list)?|टू ?डू(?: लिस्ट)?|tasks?(?: list)?|टास्क(?: लिस्ट)?|लिस्ट|सूची|list)';
  const add =
      r'(?:add|ऐड|जोड़|जोड़)\s*(?:कर दो|करदो|करना|करें|करो|दो|karo|kar do|kardo|karna|do)';
  for (final pattern in [
    '^add (.+?) to $list',
    '^(?:add |create )?(?:a |new )?$list(?: item)?[ :,-]+(?:to )?(.+)',
    '^$list (?:में|mein|me) (.+?) $add',
    '^(.+?) $list (?:में|mein|me) $add',
  ]) {
    final match = RegExp(
      '$pattern[.!।]*\$',
      caseSensitive: false,
    ).firstMatch(text);
    if (match != null) {
      final title = match[1]!.trim();
      if (RegExp(r'^(my |meri )?list ', caseSensitive: false).hasMatch(text) &&
          todayQuery(text)) {
        return null;
      }
      if (RegExp(r'^(में|mein|me) ').hasMatch(title)) continue;
      return title;
    }
  }
  return null;
}

bool todayQuery(String input) {
  final q = input
      .toLowerCase()
      .replaceAll(RegExp(r"[?.,!।'’]"), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (RegExp(r'^(please )?remind me|याद दिला').hasMatch(q)) return false;
  return (q.contains('today') &&
          RegExp(
            r'\b(what|whats|tell me|read|show|do i have|anything|list|my tasks|my schedule)\b',
          ).hasMatch(q)) ||
      (RegExp(r'आज|aaj|aj ').hasMatch(q) &&
          RegExp(
            r'क्या|कौन|बताओ|बताइए|सुनाओ|kya|batao|sunao|schedule|शेड्यूल|tasks|plan',
          ).hasMatch(q));
}

String normalize(String input) {
  var text = input
      .trim()
      .replaceAllMapped(
        RegExp('[०-९]'),
        (m) => (m[0]!.codeUnitAt(0) - 0x966).toString(),
      )
      .replaceFirst(
        RegExp(r'^(please |कृपया |प्लीज )', caseSensitive: false),
        '',
      )
      .replaceFirst(RegExp(r'^(मुझे |मुझको |mujhe )'), '')
      .replaceFirst(
        RegExp(
          r'(याद दिला(ना|ओ| देना| दीजिए|इए)|yaad dila(na| dena|o))[\s।.!]*$',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(
        RegExp(
          r'हर दिन|हर रोज़?|रोज़ाना|रोजाना|रोज़|रोज|\b(?:rozana|har din|roz)\b',
        ),
        ' daily ',
      )
      .replaceAll(RegExp(r'सोमवार से शुक्रवार तक|हर कार्यदिवस'), ' weekdays ')
      .replaceAll(RegExp(r'(^|\s)(कल|kal)(?=\s)'), ' tomorrow ');
  const nums = [
    'शून्य',
    'एक',
    'दो',
    'तीन',
    'चार',
    'पांच',
    'छह',
    'सात',
    'आठ',
    'नौ',
    'दस',
    'ग्यारह',
    'बारह',
  ];
  const roman = [
    'zero',
    'ek',
    'do',
    'teen',
    'chaar',
    'paanch',
    'chhe',
    'saat',
    'aath',
    'nau',
    'das',
    'gyarah',
    'barah',
  ];
  text = text
      .replaceAll(RegExp(r'\bpanch(?= +baje)', caseSensitive: false), 'paanch')
      .replaceAll(RegExp(r'\bchar(?= +baje)', caseSensitive: false), 'chaar');
  for (var i = 1; i < roman.length; i++) {
    text = text.replaceAll(
      RegExp(
        '\\b${roman[i]}(?= +(?:baje|minutes?|ghante))',
        caseSensitive: false,
      ),
      '$i',
    );
  }
  text = text.replaceAll('पाँच', 'पांच').replaceAll('छः', 'छह');
  for (var i = 1; i < nums.length; i++) {
    text = text.replaceAll(
      RegExp(r'(^|\s)' + nums[i] + r'(?=\s*(बजे|मिनट|घंट))'),
      ' $i',
    );
  }
  text = text.replaceAllMapped(
    RegExp(
      r'(\d+) *(मिनट|घंटे|घंटा|minute[s]?|ghante) *(के बाद|बाद|में|baad|mein)',
    ),
    (m) =>
        ' in ${m[1]!}${m[2]!.startsWith('मि') || m[2]!.startsWith('min') ? ' minutes ' : ' hours '}',
  );
  text = text.replaceAllMapped(
    RegExp(
      r'(?:(सुबह|शाम|दोपहर|रात|subah|shaam|sham|raat)\s*)?(साढ़े |साढ़े |saadhe |sadhe )?(\d{1,2})(:\d\d)?\s*(बजे|baje)',
    ),
    (m) {
      final period = m[1];
      final suffix = period == null
          ? ''
          : (['सुबह', 'subah'].contains(period) ||
                    (['रात', 'raat'].contains(period) &&
                        (int.parse(m[3]!) <= 4 || m[3] == '12'))
                ? 'am'
                : 'pm');
      return ' at ${m[3]!}${m[2] != null ? ':30' : m[4] ?? ''}$suffix ';
    },
  );
  return text
      .trim()
      .replaceFirst(RegExp(r'\s(की|का|के)$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

({String title, DateTime? time, int repeat}) parse(String input, DateTime now) {
  var title = normalize(
    input,
  ).replaceFirst(RegExp(r'^remind me (to |about )?', caseSensitive: false), '');
  final daily = RegExp(
    r'\b(every day|daily|every weekday|weekdays)\b',
    caseSensitive: false,
  );
  final recurrence = daily.firstMatch(title);
  int repeat = recurrence == null
      ? 0
      : recurrence[0]!.toLowerCase().contains('weekday')
      ? 2
      : 1;
  title = title.replaceFirst(daily, '');
  final relative = RegExp(
    r'\bin (\d{1,4}) (minute|hour)s?\b',
    caseSensitive: false,
  ).firstMatch(title);
  DateTime? time;
  if (relative != null) {
    time = now.add(
      Duration(
        minutes:
            int.parse(relative[1]!) *
            (relative[2]!.toLowerCase() == 'hour' ? 60 : 1),
      ),
    );
    title = title.replaceFirst(relative[0]!, '');
  } else {
    final clock = RegExp(
      r'\bat (\d{1,2})(?::([0-5]\d))?\s*([ap]\.?m\.?)?(?=\s|$)',
      caseSensitive: false,
    ).firstMatch(title);
    if (clock != null) {
      var h = int.parse(clock[1]!);
      final suffix = clock[3]?.toLowerCase();
      if (suffix == null ? h < 24 : h >= 1 && h <= 12) {
        if (suffix != null) h = h % 12 + (suffix.startsWith('p') ? 12 : 0);
        final tomorrow = RegExp(r'\btomorrow\b', caseSensitive: false);
        time = DateTime(
          now.year,
          now.month,
          now.day,
          h,
          int.parse(clock[2] ?? '0'),
        );
        if (tomorrow.hasMatch(title) || !time.isAfter(now)) {
          time = DateTime(now.year, now.month, now.day + 1, h, time.minute);
        }
        title = title.replaceFirst(clock[0]!, '').replaceFirst(tomorrow, '');
      }
    }
  }
  return (
    title: title.trim().replaceAll(RegExp(r'\s+'), ' '),
    time: time,
    repeat: repeat,
  );
}
