# Контракт интерфейса и локального сервера v1

Все маршруты под /api/v1. JSON UTF-8. ID — строки, даты YYYY-MM-DD включительно, отметки времени UTC, деньги в копейках, проценты в десятичных строках, отсутствие значения null с причиной в reasons. Штатные диапазоны не ограничены размером одного запроса Ozon. Отсутствие истории отражается в coverage. Сервер генерирует OpenAPI, CI сверяет типы TypeScript. Добавление необязательного поля совместимо, смена единицы или ключа требует новой версии.

| Метод и путь | Вход → результат |
|---|---|
| GET /health | До сессии только ready. С сессией build, instanceId, schemaVersion |
| POST /session | Одноразовый nonce → cookie и csrfToken |
| GET /profile | mode demo/read/manage, capabilities, причины ограничений, состояние источников и lastSuccessUtc |
| POST /connections | source performance или seller, clientId, secret → проверка чтения и сохранение при успехе. Вернуть только статус и маску ID |
| POST /sync | sources[], from, to → 202 {jobId}, совпавший запрос возвращает тот же ID |
| GET /sync/{id} | state queued/running/deferred/done/partial/failed, progress, gaps[], errors[] |
| POST /table | Параметры ниже → снимок всех отобранных строк, групп и итогов. Только локальное чтение |
| GET /series | sku, campaignId при необходимости, from, to → days[], events[], coverage |
| GET /preferences и PUT /preferences | version, columns[], filters, periodPreset, view → сохранённые настройки профиля |
| POST /changes/preview | Одна операция и цели → batchId, expiresUtc, items[], warnings[], canApply |
| POST /changes/{id}/apply | Заголовок Idempotency-Key и confirmed=true → 202 {batchId,state} |
| GET /changes/{id} | state, items[] с before, after, observed, state, errorCode |
| GET /audit | cursor, limit 1–200, sku или campaignId → events[], nextCursor |
| POST /shutdown | Завершение с проверкой сессии и CSRF → 202 |

## Таблица

```json
{"from":"2026-11-01","to":"2026-11-02","compare":"previous","view":"products","filters":{"states":["active"],"query":"A","placements":[],"strategies":[],"ranges":{"spendKop":{"min":1000}}},"sort":[{"field":"spendKop","dir":"desc"}]}
```

Ответ содержит snapshotId, asOf по источникам, coverage, summary, groups[], rows[]. Режимы products / campaigns. В обоих случаях rows плоские с ключом (campaignId,sku), groups содержат campaignId и агрегаты. Клиент собирает раскрытие локально. Поля статистики summary, groups и rows имеют общий формат current, previous, delta. В previous и delta допустим null при compare=none. Диапазон фильтра включительный, пустой массив означает всё. Числовые фильтры применяются к текущему периоду, затем те же ключи используются для предыдущего. Пример элемента rows с сокращённым набором полей:

```json
{"campaignId":"1","sku":"A","offerId":"DEMO-A","revision":"r7","bidKop":800,"fbo":15,"fbs":2,"current":{"spendKop":8000,"clicks":10,"avgCpcKop":800,"attributedKop":40000,"adPct":"20.00","orderedKop":100000,"cpcAllPct":"12.00"},"reasons":{"competitiveBidKop":"unverified"},"canEditBid":false}
```

Полный состав определён [столбцами](superpowers/specs/2026-12-15-reklama-design.md) и [словарём](metrics.md). Остальные ключи current — views, ctrPct, cart, cartPct, cartCostKop, orders, orderCostKop, modelSalesKop, units. Текущие поля группы — title, state, strategy, placements, weekKop, weekStart, leftKop, coveragePct, revision, canEditBudget, canChangeStatus. Текущие поля товара — title, imageUrl, memberState, competitiveBidKop, warehouseCount. Суммы и коэффициенты рассчитывает сервер.

## Изменения

```json
{"action":"bid","operation":"increase_pct","value":1250,"targets":[{"campaignId":"1","sku":"A","revision":"r7"}]}
```

Здесь 1250 базисных пунктов = +12,5%, 800 → 900 коп. Для bid разрешены set, add (знаковые копейки), increase_pct (знаковые базисные пункты). Для budget только set в копейках, для status только set со значением active или paused. У последних двух sku отсутствует. Процент считать от before один раз. Несколько последовательных нажатий ± объединять в одно итоговое set. Проверять конечную точность и допустимый шаг, отрицательные и нулевые ставки отклонять.

1. Preview не пишет в Ozon. Сервер устраняет одинаковые цели, отклоняет несовместимые, проверяет разрешения, стратегию, единицы, лимиты и актуальность. Возвращает неизменяемый снимок изменений с TTL 120 с. Например элемент items — {"campaignId":"1","sku":"A","before":800,"after":900,"state":"ready"}. Правка требует нового preview.
2. Apply принимает только существующий снимок этой сессии. В транзакции закрепить ключ и единственный переход ready → queued. Повтор с тем же ключом и запросом возвращает исходный результат, иное тело или повтор с другим ключом для принятого batch — 409. В режиме demo или read отправка запрещена на сервере.
3. Последовательно по кампании под локальной блокировкой перечитать внешние значения, стратегию и зависящие настройки. При расхождении revision пропустить затронутую кампанию, вернуть conflict. Между чтением и записью остаётся риск внешней гонки. Не обещать атомарность между кабинетами.
4. Зафиксировать sending и событие до внешнего запроса. После ответа перейти в verifying. Перечитать фактическое состояние с задержками 2, 10, 30, 120 и 600 с с учётом лимитов. applied только при совпадении после чтения. Явный отказ — rejected. Обрыв после отправки, рестарт в sending или отсутствие подтверждения — unknown с повторным чтением, без автоматического повтора записи. Совпадение означает подтверждение состояния, не авторства.
5. Пачка done при полном успехе, partial при смешанном результате, failed при полном отказе, pending_check при наличии unknown. Успешные строки не повторять. До разрешения unknown блокировать новую запись на эту цель. Журнал добавляется при каждом переходе. Возврат значения только новым подтверждённым изменением с актуальной версией.

Ошибки вида {"code":"STALE_REVISION","message":"Ставка изменилась в Ozon","retryable":false,"requestId":"demo-1"}. 401 — сессия, 403 — нет права, 409 — конфликт, 410 — истёк preview, 422 — неверные данные, 503 — источник недоступен. Не пересылать сырые ошибки провайдера.
