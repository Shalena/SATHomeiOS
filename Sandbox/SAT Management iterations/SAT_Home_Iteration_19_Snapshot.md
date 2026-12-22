# SAT Home · Знімок ітерації 19

22.12.2026 · SAT Management · Redesign / Light & Dark

**Статус:** дизайн-рішення погоджені, Confluence синхронізовано. Основний пакет застосовано у Figma за звітом Codex; виявлено 6 візуальних зауважень і 1 відкрите питання. Коригувальний пакет накопичується, ще не застосований. I18 iOS: реалізацію брендингу закомічено й запушено в main (`5cbd659`), робоча копія чиста; фізичний запуск не підтверджено. Реалізація I19 в iOS / Android не підтверджена. Знімок фіксує стан, а не закриття ітерації.

## 1. Погоджені рішення

- Дві теми: системна за замовчуванням; ручне перемикання в Settings → Тема оформлення (Системна / Світла / Темна). Нативне збереження налаштування і реакція на OS належать реалізації застосунку.
- SATRed #E3000F — основні CTA і критичні помилки; SATBurgundy #4F0B0B — звичайні попередження, фірмовий елемент, футер; SATTeal #12879F — процеси пошуку, підключення, оновлення. Бурштиновий і старий зелений не вводити. Нейтральний List/Grid, недоступність без червоного акценту. Темний фон графітовий, не чорний.
- Затверджено заміну Typography Book I17: Nunito Sans ExtraBold 800 для заголовків; Montserrat Regular 400 / Medium 500 / SemiBold 600 для іншого тексту. 16 SAT Text Styles. Inter видаляємо з активного продуктового тексту; системний статус-бар і технічний monospace не змінюємо.
- Створено Style Book: Radius, Spacing, Effects, Motion. Картки — м'які широкі тіні без офсету, два шари. Пристрої — окремі тіні та контактна тінь. Градієнт футера плавний, без різкого переходу до бордового.
- HOME: лого I18 40×40, вертикальна риска і назва дому поруч, Settings справа. Зберігаємо індикатор каналу зв'язку та функціональні переходи. Нейтральний List/Grid, прозорі фотореалістичні пристрої: котел Chip Pro з сайту, термостат і ватметр — тимчасові concept stubs до наявності реальних фото. Фото центроване між краєм рядка і розділювачем. Не замінювати бізнес-метрики умовними значеннями прототипу.
- Плашка резервування компактна: «Резервна копія застаріла», «Щоб зберегти можливість відновити доступ до всіх домів.», «Оновити копію». Бордовий акцент, не SATRed. Статуси інших warning і їхні дії зберігаємо.
- Фірмова молекула — точна форма з Figma сайту, а не довільні кола. Угорі екрану декоративний неповний фрагмент Light 13% #4F0B0B / Dark 19% #B58A86, без перекриття UI. На звичайних картках її немає. Footer — плавна бордова текстура, CTA SATRed.
- HOME foreground refresh / connecting: молекула пульсує **позаду** зображення (SATTeal, 1,6 с, opacity 48–100–48%, scale 0,985–1,025–0,985). Оновлення без тексту «Оновлення…», при підключенні залишити «Підключення…». У звичайному стані та після завершення/помилки анімація відсутня; пасивне опитування не запускає постійний рух.
- ADD: Back, центрований заголовок «Додати пристрій», «Пристрої поруч», вертикальні розділювачі та Bluetooth-контейнери. Нова пошукова анімація — SAT Loader з нерухомою бірюзовою молекулою-анкером і потовщеними обертовими дугами (SVG stroke 48, цикл 1,92 с); центр кола проходить через центр анкера, без білого розриву і вертикального зсуву. Візуальний розмір 30×30. «Повторити пошук» — сіра disabled тільки під час пошуку, SATRed після завершення.
- Глобальна Info ⓘ видаляється з активних екранів. Загальна інформація — Settings → Про застосунок. Функціональна інформація про пристрої, іконки warning і маршрути доступу залишаються.
- Інші екрани лише мігрують спільні токени, компоненти, теми та глобальну Info; не переробляти їхній UX чи бізнес-логіку.

### Color Book: базові кольори

| Token | HEX |
|---|---|
| SATRed | #E3000F |
| SATBlack | #000000 |
| SATWhite | #FFFFFF |
| SATGraphite | #454E52 |
| SATTeal | #12879F |
| SATBurgundy (новий) | #4F0B0B |
| SATGray | #C7CBCD |
| SATLightGray | #F0F2F3 |
| DarkBackground (новий) | #222629 |
| DarkSurface (новий) | #303538 |

Повний перелік semantic tokens, 16 Text Styles і параметри тіней — у затвердженому MD та Confluence, не виводити нові значення самостійно.

## 2. Confluence — стан після синхронізації

| Сторінка | Версія |
|---|---:|
| [Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837/Design+System) | 20 |
| [Color Book](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/17235971/Color+Book) | 2 |
| [Typography Book](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/17694728/Typography+Book) | 3 |
| [Style Book](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/18481153/Style+Book) | 1 |
| [HOME](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818/HOME+Home+Screen) | 58 |
| [ADD](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847/ADD+Add+Device+Screen) | 23 |
| [App Navigation](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/229527/App+Navigation) | 49 |

Версії зафіксовані на момент застосування пакета, не твердження про майбутній стан. Коригувальний пакет ще не синхронізуємо.

## 3. Figma — виконано за звітом Codex

Файл [SAT Systems](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems). Контрольні версії: [Before Redesign](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?version-id=2435863404198296807), [After Redesign](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?version-id=2435913216717800641).

| Показник | Результат звіту |
|---|---:|
| Активні телефонні фрейми Screens / Interactive Prototype | 192 / 293 = 485 |
| Нові функціональні фрейми | 6 |
| Review / тестові фрейми | 27 |
| Оновлені HOME-стани шапки і компонентів | 55 |
| SAT Colors | 37 змінних, Light та Dark modes |
| Typography | 16 стилів (10 оновлено, 6 додано) |
| Effect styles | 8 |
| Спільні компоненти оновлено / створено | 12 / 8 |
| Цілі interactions розв'язано | 230/230 |
| Точки старту | 24 збережено, 2 тестові додано |

У 485 активних фреймах Codex не виявив видимих Inter-підписів поза системним статус-баром. 942 системні інстанси Inter (370 + 572) залишено свідомо. Є CSV-інвентар. Вивід усіх локалей, Dynamic Type, Reduce Motion та нативні поведінки не тестувалися повністю. Збережено ідентифікатори існуючих фреймів; попарну рівність усіх реакцій до/після не підтверджено. Живий Present перевірявся Codex за основними маршрутами First Home, ADD, Settings, теми та два Pulse. SAT Management перевірила текст звіту й PNG, але не виконувала незалежний живий аудит Figma.

Вихідна молекула сайту (805:5) виявилася растровою заливкою. За окремим погодженням Codex створив точне трасування alpha-контуру (7 контурів, допуск 0,7 px). Оригінал маски збережено в пакеті; SVG трасування — у звіті. Loader у Figma представлено чотирма фазами Smart Animate по 480 мс; Pulse — двома по 800 мс. Канонічний SVG — еталон для реалізації, не припущення про підтримку SMIL Figma.

### Посилання

- [12 пар Light/Dark для візуальної перевірки](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=425-3274)
- [Color Book](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=389-6988) / [Typography Book](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=395-3053) / [Style Book](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=414-5950)
- [Основний інтерактивний прототип](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=43-609&page-id=43%3A608) / [First Home](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=91-1523&page-id=43%3A608)
- [Refresh Pulse](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=433-8638&page-id=43%3A608) / [Connecting Pulse](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=433-8751&page-id=43%3A608) / [Stop](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=433-8527&page-id=43%3A608)
- [Еталонний HTML-прототип HOME](https://sat-home-i19-prototype.greatredwood6.chatgpt.site/#home) / [ADD](https://sat-home-i19-prototype.greatredwood6.chatgpt.site/#search). Стенд використовує демонстраційні дані; зовнішні кнопки станів не є UI продукту.

## 4. Коригувальний пакет — відкритий, не застосовано

| ID | Пріоритет | Зауваження |
|---|---|---|
| I19-C01 | Високий | У warning «У домі немає координатора» обрізана кнопка — висота за контентом, перевірити всі warning. |
| I19-C02 | Середній | У статус-барі не видно іконок сигналу, Wi-Fi та батареї — відновити через системний компонент. |
| I19-C03 | Середній | Молекула перетинається з іконкою каналу зв’язку — скоригувати позицію, не змінюючи форму й прозорість. |
| I19-C04 | Середній | Картки HOME List та фото менші за еталон — відновити пропорції звичайного List з HTML, підтримати прокручування щільних списків. |
| I19-C05 | Візуальний | Піктограма Grid нагадує кубик — повернути контурні плитки 2×2. |
| I19-C06 | Візуальний | «Готовий до додавання» сірий — застосувати затверджений семантичний бірюзовий для доступного стану. |

**I19-Q01:** місце дії «Приєднатися» на HOME. Codex свідомо зберіг її функціональність, у тестовому стенді її не було. Не видаляти маршрут без окремого погодження.

**Не узгоджені дані About:** версія, номер збірки, виробник, контакти підтримки. У Figma позначені «—»; не вигадувати значення. Це окремі дані, а не чотири дефекти макета.

До відмашки користувачки нічого не застосовувати, накопичувати наступні зауваження. Після погодження — коригувальний MD, перевірка до/після, звіт Codex.

## 5. Реалізація та подальша робота

- iOS / Android: виконання пакета I19 не підтверджене. Підготувати handoff для реалізації після приймання дизайну. До цього не змінювати код, функціональність, навігацію та бізнес-логіку.
- **Оновлення 22.12.2026 після підтвердження Xcode Codex:** I18 iOS реалізовано й запушено в `main` — [коміт 5cbd659](https://github.com/Shalena/SATHomeiOS/commit/5cbd6599fab577ac3afbd687bb2ceeb933819001) (Apply SAT branding to Home, launch screen and app icon). Повторна локальна перевірка: HEAD та origin/main = `5cbd6599fab577ac3afbd687bb2ceeb933819001`, `git status --short --branch` → `## main...origin/main`, інших рядків немає. Попередній dirty-стан на HEAD `440e74c` був актуальним до push, тепер не є поточним.
- [Звіт I18 iOS](https://github.com/Shalena/SATHomeiOS/blob/5cbd6599fab577ac3afbd687bb2ceeb933819001/Sat%20iOS%20Coding%20iterations/Iteration-18-Logo-iOS.md): Logo HOME 40 pt, нативний LaunchScreen 120 pt, AppIcon 1024×1024 реалізовані. Раніше виконано збірки й тестові прогони; відомі обмеження задокументовано. Після нової вимоги погоджувати тести додаткових прогонів не було. На фізичному iPhone застосунок не встановлювали й не запускали; користувацька перевірка ще попереду. Цей знімок не прирівнює commit/push до повної ручної перевірки. SAT Management не запускав нових тестів, не змінював код iOS.
- Після виправлень перевірити HOME List/Grid, warning, No Homes, empty, refresh/connection, ADD scanning/found/empty, Settings theme/about, обидві теми, довгі тексти й навігацію. Нативне відображення системної теми, persistence, Dynamic Type, Reduce Motion, BLE і дані перевіряються вже в реалізації.
- Після одержання звіту реалізації звірити видалення Inter з активного продуктового тексту iOS/Android; системні шрифти не змінювати. Попередні знімки залишити як історію; I19 замінює I17 Typography Book.

## 6. Пакети і матеріали

- [Затверджений ZIP Figma I19](https://chatgpt.com/library?file_id=libfile_dc7e2560df688191832ba64d2a4a78ad&account_id=personal) — `SAT_Home_I19_Figma_Package.zip` (MD, SVG, PNG, WebP, HTML, SHA256SUMS). SHA-256 `dd9aff3126b57b83a8660473d30b34a06ec3ef88a3b8baaaa4795d0e661fa52e`.
- [Специфікація Figma I19](https://chatgpt.com/library?file_id=libfile_f26694cd07048191a760b2884287fb8d&account_id=personal).
- [Звіт Codex ZIP](https://chatgpt.com/library?file_id=libfile_5fe7aaab750881918a95e8f8dadcfbfc&account_id=personal) — MD, 32 PNG, SVG та CSV. SHA-256 `b1520bb073d77390a52a0b293955c12e913344f6fc3d556c61b6f9f4cc66c614`.
- [Коригувальний пакет I19](https://chatgpt.com/library?file_id=libfile_5768a91d720081919ca80d4c17e22756&account_id=personal) — 6 зауважень, 1 відкрите питання, не застосовано.

**Правило:** Confluence — джерело вимог, Figma — дизайн та прототип, Git — історія знімків та код; знімок не є новою командою на зміни. Не застосовувати експерименти без погодження користувачки.
