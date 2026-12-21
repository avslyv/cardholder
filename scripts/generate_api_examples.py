"""Derive the saved create/merge/reload story from the OpenAPI examples.

The collection owns its runnable requests, scripts and environment variables.
The collection version follows the API version in OpenAPI.
"""
from copy import deepcopy
import json
from pathlib import Path

DOCS = Path(__file__).resolve().parents[1] / "docs"
JSON = "application/json"


def pretty(data):
    return json.dumps(data, ensure_ascii=False, indent=2)


def photo_examples(spec, collection, created):
    """The photo folder operates on a newly created card, independently of the merge."""
    photo = spec["paths"]["/api/v1/cards/{id}/photo"]
    uploads = photo["put"]["responses"]["200"]["content"][JSON]["examples"]
    first, second = (uploads[key]["value"] for key in ("uploaded", "replaced"))
    removed = photo["delete"]["responses"]["200"]["content"][JSON]["example"]
    for response in (first, second, removed):
        response.update(dict(created, updated_at=response["updated_at"]))

    conflict = spec["components"]["responses"]["PhotoChanged"]["content"][JSON]["example"]
    missing = photo["get"]["responses"]["404"]["content"][JSON]["examples"]["photo_not_found"]["value"]
    versions = {"{{initialPhotoVersion}}": first["photo_version"], "{{photoVersion}}": second["photo_version"]}
    scenarios = {
        "Загрузить первое фото": (200, "После загрузки фото", first),
        # A successful GET streams the JPEG. Only the error is a JSON example.
        "Получить фото": (404, "После удаления фото", missing),
        "Заменить фото": (200, "После замены фото", second),
        "Замена фото с устаревшей версией": (409, "Снимок уже заменили", conflict),
        "Удаление фото с устаревшей версией": (409, "Снимок уже заменили", conflict),
        "Повторить замену после потери ответа": (200, "Снимок не изменился", second),
        "Удалить фото": (200, "Без фотографии", removed),
        "Повторить удаление фотографии": (200, "Без фотографии", removed),
    }
    folder = next(f for f in collection["item"] if f["name"] == "Фото визитки")
    for step in folder["item"]:
        request = deepcopy(step["request"])
        if not request["url"]["raw"].endswith("/photo"):
            continue
        request.pop("description", None)
        for header in request["header"]:
            if header["key"] == "X-Expected-Photo-Version":
                header["value"] = versions[header["value"]]
        url = request["url"]
        url["raw"] = url["raw"].replace("{{cardId}}", created["id"])
        url["path"] = url["raw"].removeprefix("{{baseUrl}}/").split("/")
        code, title, body = scenarios[step["name"]]
        status = {200: "OK", 404: "Not Found", 409: "Conflict"}[code]
        step["response"] = [{
            "name": title, "originalRequest": request, "status": status, "code": code,
            "_postman_previewlanguage": "json",
            "header": [{"key": "Cache-Control", "value": "no-store"},
                       {"key": "Content-Type", "value": "application/json; charset=utf-8"}],
            "cookie": [], "body": pretty(body),
        }]


def generate(spec, collection):
    collection["info"]["version"] = spec["info"]["version"]
    paths = spec["paths"]
    cards = paths["/api/v1/cards"]
    merge = paths["/api/v1/cards/{id}/merges"]["post"]
    payload = merge["requestBody"]["content"][JSON]["example"]
    merged = merge["responses"]["200"]["content"][JSON]["example"]
    created = cards["post"]["responses"]["201"]["content"][JSON]["examples"]
    requests = cards["post"]["requestBody"]["content"][JSON]["examples"]
    for key in ("person", "company"):
        created[key]["value"]["id"] = requests[key]["value"]["id"]
    photo_examples(spec, collection, created["person"]["value"])
    listings = cards["get"]["responses"]["200"]["content"][JSON]["examples"]
    edited = paths["/api/v1/cards/{id}"]["put"]["responses"]["200"]["content"][JSON]["examples"]["person"]["value"]
    edited["id"] = created["person"]["value"]["id"]
    for key, card in (("created", created["person"]["value"]), ("company", created["company"]["value"]),
                      ("edited", edited)):
        listings[key]["value"]["cards"][0]["id"] = card["id"]
    payload["updated_at"] = edited["updated_at"]
    duplicate = dict(created["person"]["value"], id=payload["duplicate_id"],
                     created_at=payload["duplicate_updated_at"], updated_at=payload["duplicate_updated_at"])
    created["duplicate"] = {"summary": "Вторая запись перед объединением", "value": duplicate}
    merged.update({key: value for key, value in payload.items() if key in edited and key != "updated_at"})
    merged.update(id=edited["id"], created_at=edited["created_at"])
    after = {"cards": [merged]}
    listings["merged"] = {"summary": "После объединения и повторного входа", "value": after}

    # Runnable requests use Postman variables. Saved requests must contain
    # the concrete ID from the matching response, even on a duplicate.
    for folder in collection["item"]:
        for item in folder["item"]:
            for response in item.get("response", []):
                headers = response["header"]
                for key, value in [("Cache-Control", "no-store"), ("X-Content-Type-Options", "nosniff")]:
                    if not any(h["key"].lower() == key.lower() for h in headers):
                        headers.append({"key": key, "value": value})
            req = item["request"]
            if req["method"] != "POST" or req["url"]["path"] != ["api", "v1", "cards"]:
                continue
            if not item.get("response"):
                continue
            is_duplicate = item["name"] == "Добавить дубликат для сравнения"
            result = duplicate if is_duplicate else created["person"]["value"]
            fields = requests["person"]["value"]
            variable = "{{duplicateId}}" if is_duplicate else "{{cardId}}"
            req["body"]["raw"] = pretty(dict(fields, id=variable))
            req["description"] = cards["post"]["description"]
            for example in item["response"]:
                original = deepcopy(req)
                if example["code"] == 400:
                    data = {"id": result["id"], "company": fields["company"]}
                else:
                    data = dict(fields, id=result["id"])
                original["body"]["raw"] = pretty(data)
                example["originalRequest"] = original
                if example["code"] == 201:
                    example["body"] = pretty(result)

    responses = spec["components"]["responses"]
    demo = next(folder for folder in collection["item"] if folder["name"] == "Демонстрация")
    steps = {step["name"]: step for step in demo["item"]}
    for name, value in [("Изменить визитку", edited),
                        ("Проверить изменения после входа", after)]:
        step = steps[name]
        success = next(r for r in step["response"] if 200 <= r["code"] < 300)
        success["body"] = pretty(value)

    step = steps["Объединить визитки"]
    # Generate every request from this operation. Copying an example from
    # PUT /cards/{id} changes both the verb and the required body.
    scenarios = {
        200: ("Визитки объединены", merged["id"], merged),
        400: ("Некорректный UUID визитки", "abc", responses["BadId"]["content"][JSON]["example"]),
        404: ("Визитка отсутствует или принадлежит другому аккаунту",
              "00000000-0000-4000-8000-000000000001", responses["MissingCard"]["content"][JSON]["example"]),
    }
    for example in step["response"]:
        name, card_id, body = scenarios[example["code"]]
        request = deepcopy(step["request"])
        request.pop("description", None)
        url = request["url"]
        url["raw"] = url["raw"].replace("{{cardId}}", card_id)
        url["path"] = url["raw"].removeprefix("{{baseUrl}}/").split("/")
        request["body"]["raw"] = pretty(payload)
        example.update(originalRequest=request, name=name, body=pretty(body))


def main():
    source = DOCS / "openapi.json"
    target = DOCS / "cardholder.postman_collection.json"
    spec = json.loads(source.read_text())
    collection = json.loads(target.read_text())
    generate(spec, collection)
    for path, obj in [(source, spec), (target, collection)]:
        text = pretty(obj) + "\n"
        if text != path.read_text():
            path.write_text(text)


if __name__ == "__main__":
    main()
