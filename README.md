<a id="readme-top"></a>

[![Contributors][contributors-shield]][contributors-url]
[![Forks][forks-shield]][forks-url]
[![Stargazers][stars-shield]][stars-url]
[![Issues][issues-shield]][issues-url]
[![License][license-shield]][license-url]



<!-- PROJECT LOGO -->
<br />
<div align="center">
  <a href="https://github.com/skfallin/bibleApp">
    <img src="docs/images/logo.png" alt="Bibbia app icon" width="100" height="100">
  </a>

<h3 align="center">Bibbia</h3>

  <p align="center">
    An Italian Bible for iPhone that behaves like a paper book: two facing pages, a page that turns under your finger, and a pen to write on it.
    <br />
    <br />
    <a href="#about-the-project">See It</a>
    &middot;
    <a href="https://github.com/skfallin/bibleApp/issues/new?labels=bug">Report Bug</a>
    &middot;
    <a href="https://github.com/skfallin/bibleApp/issues/new?labels=enhancement">Request Feature</a>
  </p>
</div>



<!-- TABLE OF CONTENTS -->
<details>
  <summary>Table of Contents</summary>
  <ol>
    <li>
      <a href="#about-the-project">About The Project</a>
      <ul>
        <li><a href="#which-iphones">Which iPhones</a></li>
        <li><a href="#privacy">Privacy</a></li>
        <li><a href="#built-with">Built With</a></li>
      </ul>
    </li>
    <li>
      <a href="#getting-started">Getting Started</a>
      <ul>
        <li><a href="#prerequisites">Prerequisites</a></li>
        <li><a href="#installation">Installation</a></li>
      </ul>
    </li>
    <li><a href="#usage">Usage</a></li>
    <li><a href="#roadmap">Roadmap</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#contact">Contact</a></li>
    <li><a href="#acknowledgments">Acknowledgments</a></li>
  </ol>
</details>



<!-- ABOUT THE PROJECT -->
## About The Project

[![The Gospel of John open on two facing pages, with red underlines and a yellow highlight][product-screenshot]][product-screenshot]

Bibbia was made for iPhone Duo. Unfold the phone and you have an open book in your hands, with a page on each side of the fold. Take a corner and the paper bends and follows your finger.

<p align="center">
  <img src="docs/images/page-turn.gif" alt="A page curling and turning as the finger drags it" width="720">
</p>

* **Five versions, all offline.** Riveduta (1927), Diodati (1885), Bibbia della libertà (2026), Nuova Traduzione Aperta (2026) and Bibbia Aperta (2026).
* **Only the versions you want.** Your profile says what each version is, and you can hide the ones you do not read.
* **A pen that knows the text.** Circle, underline or highlight with a finger or Apple Pencil. The stroke snaps to the words, follows them when the text size changes, and the verse stays marked in the other versions too.
* **Your page, your way.** Six typefaces, seven text sizes, line spacing, and six papers: three light, three dark. The words of Jesus can be red or blue.
* **Your place, kept.** Mark the verse where you stopped, and add bookmarks, each with a page of notes to draw and write on.
* **A gentle habit.** A daily goal in minutes or chapters, a streak that forgives rest days, nine wax seals to earn, and reminders if you want them.

The app's interface is in Italian. This README gives button names as they appear, with a translation.

| Page look | Index and profile |
| :---: | :---: |
| ![The panel for typeface, line spacing, paper and zoom][look-screenshot] | ![The panel with the profile, the books and the chapters][index-screenshot] |

### Which iPhones

Any iPhone with iOS 27.2 or later. On an unfolded Duo you read two facing pages; on a closed Duo, or any other iPhone held upright, you read one. Turn a regular iPhone on its side and the two pages come back.

![Bibbia on iPhone 18 Pro: the pen, the index and the dark page with its settings][iphone-screenshot]

### Privacy

There is no account to create and no server of ours. Your marks, notes and reading days live on the phone, with a copy in your own private iCloud database if you use iCloud. The full policy, in Italian, is in [`PRIVACY.md`](PRIVACY.md).

### Built With

* [![Swift][Swift]][Swift-url]
* [![SwiftUI][SwiftUI]][SwiftUI-url]
* [![UIKit][UIKit]][UIKit-url]
* [![Metal][Metal]][Metal-url]
* [![CloudKit][CloudKit]][CloudKit-url]
* [![XcodeGen][XcodeGen]][XcodeGen-url]

No third-party code runs in the app.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- GETTING STARTED -->
## Getting Started

The Xcode project is generated from `project.yml`, so it is not in the repo. These steps create it.

### Prerequisites

* A Mac with Xcode 27.2 or later and its iOS simulator
* [XcodeGen](https://github.com/yonaskolb/XcodeGen)
  ```sh
  brew install xcodegen
  ```

### Installation

1. Clone the repo
   ```sh
   git clone https://github.com/skfallin/bibleApp.git
   cd bibleApp
   ```
2. Generate the project and open it
   ```sh
   xcodegen generate
   open Bibbia.xcodeproj
   ```
3. Choose the `Bibbia` scheme and an iPhone simulator, and press Run. The simulator needs no developer account.
4. To run it on your own iPhone, first change these values in `project.yml` to your own, then run `xcodegen generate` again:
   * `DEVELOPMENT_TEAM`
   * `PRODUCT_BUNDLE_IDENTIFIER` of the `Bibbia` target
   * the iCloud container `iCloud.com.skfallin.bibbia`, which is also named in `Sources/Cloud.swift`

   iCloud and push notifications need a paid Apple Developer account.

Run the tests with any simulator you have installed:

```sh
xcodebuild test -scheme Bibbia -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- USAGE EXAMPLES -->
## Usage

Four round buttons sit beside the page on an open Duo and below it on an upright iPhone.

| Button | What it does |
| --- | --- |
| **Segnalibro** (Bookmark) | Goes back to your place, and keeps bookmarks and their notes. A note is a page with the verse at the top, as you marked it: draw with a finger, add text and shapes, and move them where you like. The arrows at the top put them in the order of the Bible or by the day you marked them. The clock beside each one sends a notification to bring you back to it, from ten minutes to a month later |
| **Versione** (Version, shown as **Aa**) | Tap to change version. Hold to change typeface, size, spacing, paper, the colour of the words of Jesus and zoom |
| **Penna** (Pen) | Opens the pen, the highlighter and the eraser |
| **Indice** (Index) | Opens the books and chapters, and your profile |

* **Turn the page:** drag across it.
* **Zoom:** pinch. Double tap to go back to the full page.
* **Mark where you stopped:** hold a verse and choose **Segna qui** (Mark here).
* **Study a verse:** hold it and choose **Studia** (Study). The screen splits: the Bible on one half, the study on the other, in three tabs. **Confronta** (Compare) puts the verse in all your versions one under the other, with the words that differ highlighted. **Parole** (Words) shows its Greek or Hebrew words: tap one for its meaning in Italian and the other verses where it occurs, or tap a word in the Bible text to light it together with the word it translates; when the match is not sure, the app says so. **Altrove** (Elsewhere) lists the passages on the same theme: tap one to open it, and go back with one tap. Tap another verse to study that one. **Fine** (Done) closes the study and returns to the page you started from.

### Rebuild the Bible texts

The texts are already in `Resources/Bible`. To build them again, download `ita1927_vpl.zip`, `ita1885_vpl.zip` and `itafb_vpl.zip` from `https://ebible.org/Scriptures/`, unzip them, and run:

```sh
python3 -I tools/testi.py ita1927_vpl.txt ita1885_vpl.txt itafb_vpl.txt
```

`nta` and `otb` come from `https://github.com/NTA-nuova-traduzione-aperta/bibbia` and `https://github.com/OpenTranslationBible/open-bible`. To build them again:

```sh
python3 -I tools/aperte.py
```

The Greek and Hebrew words of the study are in `Resources/Study`, and their Italian meanings in `tools/studio.tsv`. To correct a meaning, edit that file, download the sources named at the top of `tools/studio.py` into a folder, and run:

```sh
python3 -I tools/studio.py FOLDER
python3 tools/allinea.py
```

The passages on the same theme are in `Resources/Study/*-altrove.json`. To build them again, unzip the file from `https://www.openbible.info/labs/cross-references/` into a folder, and run:

```sh
python3 -I tools/altrove.py FOLDER
```

Which words are spoken by Jesus is in `Resources/Study/jesus.json`, taken from the World English Bible. To build it again, unzip `engwebp_usfm.zip` from `https://ebible.org/Scriptures/` into a folder, and run:

```sh
python3 -I tools/gesu.py FOLDER
```

The second command learns from the bundled versions which Italian words translate each Greek or Hebrew word, and writes the two `-links.json` files. It takes about a minute.

### Import a Bible of your own

This repository contains no Bible under copyright, neither the original nor a converted one. What it has is the tool that turns a file you own into one the app can import, on your Mac:

| You have | It becomes |
| --- | --- |
| The laparola.net PDF of the Nuova Riveduta (needs `brew install poppler`) | `NuovaRiveduta.json` |
| `it_irb20.json`, the Riveduta 2020 | `Riveduta2020.json` |
| `cei.json`, the CEI 2008 | `CEI2008.json` |

1. Convert the file: first the one you have, then the one to write.
   ```sh
   python3 -I tools/own_bible.py Bibbia.pdf ~/Documents/NuovaRiveduta.json
   python3 -I tools/own_bible.py it_irb20.json ~/Documents/Riveduta2020.json
   python3 -I tools/own_bible.py cei.json ~/Documents/CEI2008.json
   ```
2. Send the new file to your iPhone.
3. In the app open **Indice**, your profile, **Versioni della Bibbia** (Bible versions), and tap **Importa una Bibbia** (Import a Bible).

The file is JSON: `version` is `nr`, `r20` or `cei`, and `books` has, for each book code, its chapters as lists of verses. The app takes it only if it is complete:

```json
{"version": "nr", "books": {"GEN": [["verse 1", "verse 2"], ["verse 1"]], "EXO": []}}
```

The text stays on that iPhone, out of iCloud and of its backups. These texts are under copyright: do not share the file or add it to this repository.

### The App Store version

One code makes two apps:

| | Scheme `Bibbia` | Scheme `Bibbia Store` |
| --- | --- | --- |
| The five bundled versions, pen, notes, study | Yes | Yes |
| Import a Bible of your own | Yes | Not compiled in |
| Bundle identifier | `com.skfallin.bibbia` | `com.skfallin.bibbia.store` |

If you build from this repository, use `Bibbia`: it has everything. To send the other to the App Store, choose `Bibbia Store` in Xcode, then Product > Archive. In the code, `#if STORE` marks what changes.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- ROADMAP -->
## Roadmap

- [x] Page turn that follows the finger
- [x] Five offline versions
- [x] Pen, highlighter and bookmarks
- [x] Goals, streak and reminders
- [x] Private copy on iCloud
- [x] Greek and Hebrew words beside the text
- [ ] Keep the buttons off the text on regular iPhones in landscape
- [ ] Test by hand with Apple Pencil and VoiceOver on a real Duo
- [ ] TestFlight

See the [open issues](https://github.com/skfallin/bibleApp/issues) for proposed features and known issues.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- CONTRIBUTING -->
## Contributing

Bug reports and ideas are welcome: [open an issue](https://github.com/skfallin/bibleApp/issues). To propose a change to the code:

1. Fork the project
2. Create your branch (`git checkout -b feature/your-feature`)
3. Run the tests, then commit your changes
4. Push the branch (`git push origin feature/your-feature`)
5. Open a pull request

### Top contributors:

<a href="https://github.com/skfallin/bibleApp/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=skfallin/bibleApp" alt="Top contributors" />
</a>

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- LICENSE -->
## License

Copyright (C) 2026 skfallin. The code is distributed under the GNU General Public License v3.0: you can use it and change it, but if you distribute an app based on it, you must publish its source code under the same license. See [`LICENSE`](LICENSE) for more information.

Riveduta, Diodati and Bibbia della libertà are in the public domain. Nuova Traduzione Aperta and Bibbia Aperta are under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), with attribution in [`CREDITS.md`](CREDITS.md) and in the app. The Greek and Hebrew words come from MACULA Greek and STEPBible.org, and the related passages from OpenBible.info, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The avatars are by another author, under the MIT License, in `Resources/Avatars/LICENSE.txt`.

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- CONTACT -->
## Contact

[@skfallin](https://github.com/skfallin) on GitHub

Project Link: [https://github.com/skfallin/bibleApp](https://github.com/skfallin/bibleApp)

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- ACKNOWLEDGMENTS -->
## Acknowledgments

* [eBible.org](https://ebible.org) for the three public-domain Italian texts, and for the World English Bible, which marks the words of Jesus
* [Nuova Traduzione Aperta (NTA)](https://nta-nuova-traduzione-aperta.github.io) and [Open Translation Bible](https://openbible.uk) for the two CC BY-SA 4.0 Italian texts
* Winkfold avatars by Aditya ([adityakodez](https://github.com/adityakodez))
* [Best-README-Template](https://github.com/othneildrew/Best-README-Template)

<p align="right">(<a href="#readme-top">back to top</a>)</p>



<!-- MARKDOWN LINKS & IMAGES -->
[contributors-shield]: https://img.shields.io/github/contributors/skfallin/bibleApp.svg?style=for-the-badge
[contributors-url]: https://github.com/skfallin/bibleApp/graphs/contributors
[forks-shield]: https://img.shields.io/github/forks/skfallin/bibleApp.svg?style=for-the-badge
[forks-url]: https://github.com/skfallin/bibleApp/network/members
[stars-shield]: https://img.shields.io/github/stars/skfallin/bibleApp.svg?style=for-the-badge
[stars-url]: https://github.com/skfallin/bibleApp/stargazers
[issues-shield]: https://img.shields.io/github/issues/skfallin/bibleApp.svg?style=for-the-badge
[issues-url]: https://github.com/skfallin/bibleApp/issues
[license-shield]: https://img.shields.io/github/license/skfallin/bibleApp.svg?style=for-the-badge
[license-url]: https://github.com/skfallin/bibleApp/blob/main/LICENSE
[product-screenshot]: docs/images/spread.webp
[look-screenshot]: docs/images/page-look.webp
[index-screenshot]: docs/images/index.webp
[iphone-screenshot]: docs/images/iphone.webp
[Swift]: https://img.shields.io/badge/Swift-F05138?style=for-the-badge&logo=swift&logoColor=white
[Swift-url]: https://www.swift.org/
[SwiftUI]: https://img.shields.io/badge/SwiftUI-0D96F6?style=for-the-badge&logo=swift&logoColor=white
[SwiftUI-url]: https://developer.apple.com/swiftui/
[UIKit]: https://img.shields.io/badge/UIKit-2396F3?style=for-the-badge&logo=uikit&logoColor=white
[UIKit-url]: https://developer.apple.com/documentation/uikit
[Metal]: https://img.shields.io/badge/Metal-000000?style=for-the-badge&logo=apple&logoColor=white
[Metal-url]: https://developer.apple.com/metal/
[CloudKit]: https://img.shields.io/badge/CloudKit-3693F3?style=for-the-badge&logo=icloud&logoColor=white
[CloudKit-url]: https://developer.apple.com/icloud/cloudkit/
[XcodeGen]: https://img.shields.io/badge/XcodeGen-1C1C1E?style=for-the-badge&logo=xcode&logoColor=white
[XcodeGen-url]: https://github.com/yonaskolb/XcodeGen
