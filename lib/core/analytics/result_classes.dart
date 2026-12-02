/// The classes a list's numbers are sent in, so searching and browsing read the
/// same way and an exact size never leaves the app.
String resultCountClass(int count) => switch (count) {
      <= 0 => '0',
      <= 5 => '1_5',
      <= 20 => '6_20',
      _ => 'lebih_20',
    };

/// Where a chosen row was, counting from 1.
String resultPositionClass(int position) => switch (position) {
      <= 1 => '1',
      <= 3 => '2_3',
      <= 10 => '4_10',
      _ => 'lebih_10',
    };
