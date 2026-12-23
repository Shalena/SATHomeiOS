# Ітерація 19 — докази й джерела

- [Вхідне завдання](Source-request.md).
- [Маніфест початкового пакета](Source-package/SHA256SUMS.txt), усі 12 hashes збіглися під час імпорту.
- [Походження ресурсів і hashes похідних assets](Resource-provenance.json).
- [Затверджений локальний HTML-еталон](Source-package/reference/prototype.html), тільки reference, не runtime.
- [Повна Figma-специфікація](Source-package/reference/approved_Figma_spec.md).
- [Відкриті Figma corrections](Source-package/reference/Figma_Corrections_pending.md), не застосовувалися до Figma.

## Перевірки

Тести й native snapshots не виконувалися: підтвердження користувачки ще не надходило. Підготовлені test sources компілюються. Збірка не є UI/BLE перевіркою.

Логи Xcode в поточному сеансі (тимчасова директорія): `/var/folders/c5/y1c65pds6_q8x8085cs85hnm0000gn/T/ActionArtifacts/05ED92A2-920C-4484-B9C5-2A5E09B89B47/BuildProject/`.

| Збірка | Лог |
| --- | --- |
| Debug Simulator, app + test targets | [Лог](Build-logs/BuildProject-Log-20261223-093852.txt) |
| Release Simulator | [Лог](Build-logs/BuildProject-Log-20261223-094020.txt) |
| Debug iPhone, фінальна app only | [Лог](Build-logs/BuildProject-Log-20261223-094753.txt) |

Фізичний запуск/встановлення не виконувалися. Дані дому й системні налаштування користувачки не змінювалися. Ресурсні конвертації відтворюються інструментами Tools/Design у репозиторії.
