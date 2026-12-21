"""Check the two API files a reviewer imports without contacting a server."""

import json
import re
import unittest
from pathlib import Path

DOCS = Path(__file__).resolve().parents[1] / "docs"


class ApiDocumentsTest(unittest.TestCase):
    def test_only_application_operations_are_documented(self):
        spec = json.loads((DOCS / "openapi.json").read_text())
        self.assertEqual({path: set(actions) for path, actions in spec["paths"].items()}, {
            "/api/v1/users": {"post"},
            "/api/v1/sessions": {"post"},
            "/api/v1/sessions/current": {"delete"},
            "/api/v1/recovery-codes": {"get", "post"},
            "/api/v1/password": {"put"},
            "/api/v1/password-resets": {"post"},
            "/api/v1/stacks": {"get", "post"},
            "/api/v1/stacks/{stackId}": {"put", "delete"},
            "/api/v1/stacks/{stackId}/cards/{id}": {"put", "delete"},
            "/api/v1/cards": {"get", "post"},
            "/api/v1/cards/{id}": {"put", "delete"},
            "/api/v1/cards/{id}/merges": {"post"},
            "/api/v1/cards/{id}/photo": {"put", "get", "delete"},
        })
        schemas = spec["components"]["schemas"]
        card = schemas["CardInput"]
        self.assertEqual(card["properties"]["kind"]["enum"], ["person", "company"])
        self.assertEqual(card["properties"]["kind"]["default"], "person")
        self.assertEqual([x["required"] for x in card["oneOf"]], [["full_name"], ["kind", "company"]])
        self.assertEqual(card["oneOf"], schemas["Card"]["oneOf"])
        self.assertIn("* kind : varchar(10)", (DOCS / "schema.puml").read_text())
        collection = json.loads((DOCS / "cardholder.postman_collection.json").read_text())
        for path, method in [("/api/v1/cards", "post"), ("/api/v1/cards/{id}", "put")]:
            media = spec["paths"][path][method]["requestBody"]["content"]["application/json"]
            example = media["examples"]["company"]["value"]
            self.assertEqual(example["kind"], "company")
            self.assertTrue(example["company"])
            if method == "post":
                self.assertNotIn("full_name", example)
            self.assertIn(example, [json.loads(item["request"]["body"]["raw"].replace("{{companyId}}", example.get("id", "")))
                                    for item in collection["item"][1]["item"]
                                    if item["request"]["method"] == method.upper()
                                    and "компани" in item["name"].lower()])
        self.assertEqual(set(schemas["Card"]["required"]), {"id", "created_at", "updated_at", *schemas["CardInput"]["properties"]})

    def test_optional_details_match_card_examples_and_database_diagram(self):
        api = json.loads((DOCS / 'openapi.json').read_text())
        diagram = (DOCS / 'schema.puml').read_text()
        fields = {'url': 2048, 'address': 512, 'birthday': 10, 'social_profile': 512,
                  'messenger': 512, 'notes': 2000}
        for field, limit in fields.items():
            with self.subTest(field=field):
                column = 'birthday : date' if field == 'birthday' else f'* {field} : varchar({limit})'
                self.assertIn(column, diagram)
                self.assertNotIn('* birthday :', diagram)
                for schema in ('CardInput', 'Card'):
                    prop = api['components']['schemas'][schema]['properties'][field]
                    self.assertEqual((prop['type'], prop['maxLength']), ('string', limit))
                for path, method in [('/api/v1/cards', 'post'), ('/api/v1/cards/{id}', 'put')]:
                    body = api['paths'][path][method]['requestBody']['content']['application/json']
                    self.assertTrue(body['examples']['person']['value'][field])

    def test_postman_demo_covers_openapi(self):
        spec = json.loads((DOCS / "openapi.json").read_text())
        collection = json.loads((DOCS / "cardholder.postman_collection.json").read_text())
        variables = {v["key"]: v["value"] for v in collection["variable"]}
        self.assertEqual(variables["baseUrl"], spec["servers"][0]["url"])
        operations = {(method.upper(), path): operation
                      for path, methods in spec["paths"].items()
                      for method, operation in methods.items()}
        demo = collection["item"][0]
        self.assertEqual(demo["name"], "Демонстрация")
        covered = set()
        for step in demo["item"]:
            with self.subTest(step=step["name"]):
                request = step["request"]
                path = request["url"]["raw"].removeprefix("{{baseUrl}}").replace("{{cardId}}", "{id}")
                for variable in ("{{stackId}}", "{{favoritesId}}"):
                    path = path.replace(variable, "{stackId}")
                key = request["method"], path
                operation = operations[key]
                auth = request.get("auth", collection["auth"])
                protected = bool(operation.get("security", spec["security"]))
                self.assertEqual(auth["type"], "bearer" if protected else "noauth")
                headers = {h["key"]: h["value"] for h in request["header"]}
                self.assertEqual(headers["Accept"], "application/json")
                if "requestBody" in operation:
                    self.assertEqual(headers["Content-Type"], "application/json")
                    media = operation["requestBody"]["content"]["application/json"]
                    example = media["example"] if "example" in media else media["examples"]["person"]["value"]
                    raw = request["body"]["raw"].replace("{{accountEmail}}", example.get("email", ""))
                    if key == ("POST", "/api/v1/cards"):
                        variable = "{{duplicateId}}" if step["name"] == "Добавить дубликат для сравнения" else "{{cardId}}"
                        self.assertEqual(json.loads(raw)["id"], variable)
                        raw = raw.replace(variable, example["id"])
                    if path == "/api/v1/cards/{id}/merges":
                        for field, name in [("duplicate_id", "duplicateId"), ("updated_at", "cardVersion"),
                                          ("duplicate_updated_at", "duplicateVersion")]:
                            self.assertIn("{{" + name + "}}", raw)
                            raw = raw.replace("{{" + name + "}}", example[field])
                    if path == "/api/v1/password-resets":
                        issued = spec["paths"]["/api/v1/recovery-codes"]["post"]["responses"]["201"]
                        raw = raw.replace("{{recoveryCode}}", issued["content"]["application/json"]["example"]["code"])
                    self.assertEqual(json.loads(raw.replace("{{testPassword}}", variables["testPassword"])), example)
                else:
                    self.assertNotIn("body", request)
                response = step["response"][0]
                self.assertTrue(200 <= response["code"] < 300)
                documented = operation["responses"][str(response["code"])]
                if response["code"] == 204:
                    self.assertFalse(response["body"])
                    self.assertNotIn("content", documented)
                else:
                    media = documented["content"]["application/json"]
                    examples = ([media["example"]] if "example" in media else
                                [e["value"] for e in media["examples"].values()])
                    self.assertIn(json.loads(response["body"]), examples)
                covered.add(key)
        photos = next(folder for folder in collection["item"] if folder["name"] == "Фото визитки")
        path = "/api/v1/cards/{id}/photo"
        self.assertIn("photo_version", spec["components"]["schemas"]["Card"]["properties"])
        self.assertNotIn("photo_version", spec["components"]["schemas"]["CardInput"]["properties"])
        for step in photos["item"]:
            req = step["request"]
            if not req["url"]["raw"].endswith("/photo"):
                continue
            self.assertEqual(req["url"]["raw"], "{{baseUrl}}/api/v1/cards/{{cardId}}/photo")
            key = req["method"], path
            op = operations[key]
            headers = {h["key"]: h["value"] for h in req["header"]}
            self.assertIn(headers["Accept"], op["responses"]["200"]["content"])
            if key[0] == "PUT":
                media = op["requestBody"]["content"][headers["Content-Type"]]
                self.assertEqual(media["schema"]["format"], "binary")
                fixture = DOCS / req["body"]["file"]["src"]
                self.assertLessEqual(fixture.stat().st_size, 65536)
                self.assertTrue(fixture.read_bytes().startswith(b"\xff\xd8"))
            covered.add(key)
        self.assertEqual(covered, set(operations))

    def test_creation_retries_updates_merges_and_photo_errors(self):
        spec = json.loads((DOCS / 'openapi.json').read_text())
        collection = json.loads((DOCS / 'cardholder.postman_collection.json').read_text())
        paths = spec['paths']
        schemas = spec['components']['schemas']
        create = paths['/api/v1/cards']['post']
        self.assertNotIn('Idempotency-Key', json.dumps([create, collection]))
        self.assertIn('id', schemas['CardCreate']['required'])
        field = schemas['CardCreate']['properties']['id']
        self.assertEqual(field['format'], 'uuid')
        self.assertNotIn('id', schemas['CardUpdate']['properties'])
        self.assertIn('card_id_conflict', create['responses']['409']['content']['application/json']['examples'])
        for example in create['requestBody']['content']['application/json']['examples'].values():
            self.assertRegex(example['value']['id'], field['pattern'])
        for group in collection['item']:
            for row in group['item']:
                req = row['request']
                if req['method'] != 'POST' or req['url']['path'] != ['api', 'v1', 'cards']:
                    continue
                for response in row.get('response', []):
                    card_id = json.loads(response['originalRequest']['body']['raw'])['id']
                    self.assertRegex(card_id, field['pattern'])
                    if response['code'] == 201:
                        self.assertEqual(json.loads(response['body'])['id'], card_id)
        demo = {step['name']: step for step in collection['item'][0]['item']}
        self.assertEqual(demo['Добавить визитку']['request']['body'],
                         demo['Повторить создание после потери ответа']['request']['body'])
        self.assertIn('is_personal', schemas['CardCreate']['properties'])
        self.assertIn('personal_card', schemas['CardList']['properties'])
        self.assertIn('expected_updated_at', schemas['CardUpdate']['properties'])
        self.assertNotIn('expected_updated_at', schemas['Card']['properties'])
        self.assertIn('409', paths['/api/v1/cards/{id}']['put']['responses'])
        merge = paths['/api/v1/cards/{id}/merges']['post']['responses']
        media = merge['200']['content']['application/json']
        self.assertEqual(media['schema']['$ref'], '#/components/schemas/Card')
        self.assertNotIn('stacks', media['example'])
        self.assertIn('409', merge)
        photo = paths['/api/v1/cards/{id}/photo']
        examples = photo['get']['responses']['404']['content']['application/json']['examples']
        self.assertEqual(set(examples), {'card_not_found', 'photo_not_found'})
        self.assertIn('200', photo['delete']['responses'])
        for method in ('put', 'delete'):
            self.assertIn('409', photo[method]['responses'])
            self.assertIn({'$ref': '#/components/parameters/ExpectedPhotoVersion'}, photo[method]['parameters'])
        header = spec['components']['parameters']['ExpectedPhotoVersion']
        self.assertEqual((header['in'], header['name']), ('header', 'X-Expected-Photo-Version'))
        self.assertEqual(header['schema']['pattern'], schemas['Card']['properties']['photo_version']['pattern'])

    def test_photo_examples_follow_the_unedited_card_and_preserve_repeat_time(self):
        spec = json.loads((DOCS / 'openapi.json').read_text())
        collection = json.loads((DOCS / 'cardholder.postman_collection.json').read_text())
        group = next(g for g in collection['item'] if g['name'] == 'Фото визитки')
        steps = {step['name']: step for step in group['item']}
        photo = spec['paths']['/api/v1/cards/{id}/photo']
        created = json.loads(steps['Добавить визитку']['response'][0]['body'])
        uploads = photo['put']['responses']['200']['content']['application/json']['examples']
        first, second = (uploads[key]['value'] for key in ('uploaded', 'replaced'))
        removed = photo['delete']['responses']['200']['content']['application/json']['example']
        for before, after in ((created, first), (first, second), (second, removed)):
            self.assertGreater(after['updated_at'], before['updated_at'])
            self.assertEqual({k: v for k, v in after.items() if k not in ('photo_version', 'updated_at')},
                             {k: v for k, v in created.items() if k != 'updated_at'})
        for card in (first, second):
            self.assertRegex(card['photo_version'], '^[0-9a-f]{64}$')
        self.assertNotEqual(first['photo_version'], second['photo_version'])
        self.assertNotIn('photo_version', removed)
        conflict = spec['components']['responses']['PhotoChanged']['content']['application/json']['example']
        self.assertEqual(conflict['error']['code'], 'card_changed')
        old = ('{{initialPhotoVersion}}', first['photo_version'])
        current = ('{{photoVersion}}', second['photo_version'])
        actions = [
            ('Загрузить первое фото', 'photo.jpg', (None, None), 200, first),
            ('Заменить фото', 'photo-replacement.jpg', old, 200, second),
            ('Замена фото с устаревшей версией', 'photo.jpg', old, 409, conflict),
            ('Удаление фото с устаревшей версией', None, old, 409, conflict),
            ('Повторить замену после потери ответа', 'photo-replacement.jpg', old, 200, second),
            ('Удалить фото', None, current, 200, removed),
            ('Повторить удаление фотографии', None, current, 200, removed),
        ]
        self.assertNotEqual((DOCS / 'photo.jpg').read_bytes(), (DOCS / 'photo-replacement.jpg').read_bytes())
        self.assertEqual([name for name in steps if steps[name]['request']['url']['raw'].endswith('/photo')
                          and steps[name]['request']['method'] != 'GET'], [action[0] for action in actions])
        for name, file, versions, code, body in actions:
            step = steps[name]
            response = step['response'][0]
            self.assertEqual((response['code'], json.loads(response['body'])), (code, body))
            for request, version in zip((step['request'], response['originalRequest']), versions):
                headers = {h['key']: h['value'] for h in request['header']}
                self.assertEqual(headers.get('X-Expected-Photo-Version'), version)
                self.assertEqual(request['method'], 'PUT' if file else 'DELETE')
                if file:
                    self.assertEqual(request['body']['file']['src'], file)
                else:
                    self.assertNotIn('body', request)
        self.assertIn('image/jpeg', photo['get']['responses']['200']['content'])
        missing = steps['Получить фото']['response'][0]
        self.assertEqual(missing['code'], 404)
        self.assertEqual(json.loads(missing['body'])['error']['code'], 'photo_not_found')

    def test_empty_design_fields_are_input_only(self):
        schemas = json.loads((DOCS / 'openapi.json').read_text())['components']['schemas']
        for name, default in [('icon', 'badge'), ('pattern', 'waves'), ('finish', 'plain')]:
            field = schemas['CardInput']['properties'][name]
            self.assertEqual(field['default'], default)
            values = schemas['Card']['properties'][name]['enum']
            self.assertIn(default, values)
            self.assertNotIn('', values)
            self.assertEqual(set(field['enum']), {*values, ''})
            for model in ['CardCreate', 'CardUpdate', 'CardMerge']:
                self.assertEqual(schemas[model]['properties'][name],
                                 {'$ref': f'#/components/schemas/CardInput/properties/{name}'})

    def test_response_headers_match_the_api_middleware(self):
        spec = json.loads((DOCS / 'openapi.json').read_text())
        collection = json.loads((DOCS / 'cardholder.postman_collection.json').read_text())
        expected = {'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff'}
        for methods in spec['paths'].values():
            for operation in methods.values():
                for response in operation['responses'].values():
                    if '$ref' in response:
                        response = spec['components']['responses'][response['$ref'].split('/')[-1]]
                    for key, value in expected.items():
                        ref = response['headers'][key]['$ref']
                        header = spec['components']['headers'][ref.split('/')[-1]]
                        self.assertEqual(header['schema']['enum'], [value])
        for folder in collection['item']:
            for step in folder['item']:
                for saved in step.get('response', []):
                    headers = {h['key']: h['value'] for h in saved['header']}
                    self.assertTrue(expected.items() <= headers.items())

    def test_baseline_only_declares_tables_and_indexes(self):
        migrations = DOCS.parent / 'backend' / 'migrations'
        self.assertEqual([sql.name for sql in migrations.glob('*.sql')], ['000001_baseline.sql'])
        sql = (migrations / '000001_baseline.sql').read_text()
        for statement in re.sub(r'--[^\n]*', '', sql).split(';'):
            if statement.strip():
                self.assertRegex(statement.strip(), r'^CREATE (?:TABLE|(?:UNIQUE )?INDEX) IF NOT EXISTS ')

    def test_database_fields_match_diagram_and_api(self):
        sql = (DOCS.parent / 'backend/migrations/000001_baseline.sql').read_text()
        diagram = (DOCS / 'schema.puml').read_text()
        schemas = json.loads((DOCS / 'openapi.json').read_text())['components']['schemas']
        tables = dict(re.findall(r'CREATE TABLE IF NOT EXISTS (\w+) \((.*?)\n\);', sql, re.S))
        entities = dict(re.findall(r'entity (\w+) \{([^}]+)\}', diagram))
        self.assertEqual(set(tables), {'users', 'sessions', 'cards', 'stacks', 'stack_cards'})
        self.assertRegex(tables['cards'], r'\bid uuid PRIMARY KEY,')
        self.assertEqual(tables.keys(), entities.keys())
        fields = {}
        for table, body in tables.items():
            columns = dict(re.findall(r'^    ([a-z_]\w*) +([a-z]+(?:\(\d+\))?)', body, re.M))
            entity = dict(re.findall(r'^ +\*? *(\w+) : (\S+)', entities[table], re.M))
            self.assertEqual(columns, entity, table)
            required = set(re.findall(r'^    ([a-z_]\w*) .*?(?:NOT NULL|PRIMARY KEY)', body, re.M))
            self.assertEqual(required, set(re.findall(r'^ +\* (\w+) :', entities[table], re.M)), table)
            fields[table] = set(columns)
        # All editor fields must survive creation, replacement, merge and a fresh GET.
        editable = fields['cards'] - {
            'id', 'user_id', 'is_personal', 'photo_jpeg', 'photo_version', 'created_at', 'updated_at',
        }
        for name, extra in {
            'CardInput': set(),
            'CardCreate': {'id', 'is_personal'},
            'CardUpdate': {'expected_updated_at'},
            'CardMerge': {'duplicate_id', 'updated_at', 'duplicate_updated_at'},
            'Card': {'id', 'photo_version', 'created_at', 'updated_at'},
        }.items():
            self.assertEqual(set(schemas[name]['properties']), editable | extra, name)
        self.assertEqual(fields['cards'], {*schemas['Card']['properties'], 'user_id', 'is_personal', 'photo_jpeg'})
        self.assertEqual(fields['stacks'], (set(schemas['Stack']['properties']) - {'card_ids'}) | {'user_id', 'created_at'})

    def test_all_saved_examples_match_their_operations_and_timeline(self):
        from copy import deepcopy
        from scripts.generate_api_examples import generate

        spec = json.loads((DOCS / 'openapi.json').read_text())
        collection = json.loads((DOCS / 'cardholder.postman_collection.json').read_text())
        for folder in collection['item']:
            for step in folder['item']:
                req = step['request']
                for response in step.get('response', []):
                    with self.subTest(folder=folder['name'], step=step['name'], code=response['code']):
                        original = response['originalRequest']
                        self.assertEqual(original['method'], req['method'])
                        path = original['url']['path']
                        expected = req['url']['path']
                        self.assertEqual(len(path), len(expected))
                        for part, actual in zip(expected, path):
                            if not part.startswith('{{'):
                                self.assertEqual(actual, part)
                        self.assertEqual(original['url']['raw'], '{{baseUrl}}/' + '/'.join(path))
        demo = {step['name']: step for step in collection['item'][0]['item']}

        def success(name):
            return json.loads(demo[name]['response'][0]['body'])

        keep = success('Изменить визитку')
        duplicate = success('Добавить дубликат для сравнения')
        self.assertNotEqual(keep['id'], duplicate['id'])
        examples = demo['Объединить визитки']['response']
        self.assertEqual({e['code'] for e in examples}, {200, 400, 404})
        for item in examples:
            req = item['originalRequest']
            self.assertEqual(req['method'], 'POST')
            self.assertEqual(req['url']['path'][-1], 'merges')
            payload = json.loads(req['body']['raw'])
            self.assertEqual(payload['duplicate_id'], duplicate['id'])
            self.assertEqual(payload['duplicate_updated_at'], duplicate['updated_at'])
            self.assertEqual(payload['updated_at'], keep['updated_at'])
        merged = success('Объединить визитки')
        self.assertEqual(merged['id'], keep['id'])
        self.assertGreater(merged['updated_at'], duplicate['updated_at'])
        self.assertEqual(success('Проверить изменения после входа'), {'cards': [merged]})
        # The generator must also repair bad error requests instead of carrying
        # them into every future export.
        rebuilt = deepcopy(collection)
        for step in rebuilt['item'][0]['item']:
            if step['name'] == 'Добавить дубликат для сравнения':
                step['response'][0]['originalRequest']['body']['raw'] = '{}'
            if step['name'] == 'Объединить визитки':
                for response in step['response']:
                    response['originalRequest'] = {'method': 'PUT'}
        regenerated = deepcopy(spec)
        generate(regenerated, rebuilt)
        self.assertEqual(rebuilt, collection)
        self.assertEqual(regenerated, spec)

    def test_error_examples_use_documented_codes(self):
        spec = json.loads((DOCS / 'openapi.json').read_text())
        collection = json.loads((DOCS / 'cardholder.postman_collection.json').read_text())
        codes = spec['components']['schemas']['Error']['properties']['error']['properties']['code']['enum']

        def check(data):
            if isinstance(data, dict):
                if isinstance(data.get('error'), dict) and 'code' in data['error']:
                    self.assertIn(data['error']['code'], codes)
                for child in data.values():
                    check(child)
            elif isinstance(data, list):
                for child in data:
                    check(child)

        check(spec)
        for group in collection['item']:
            for row in group['item']:
                for saved in row.get('response', []):
                    if saved['code'] >= 400:
                        check(json.loads(saved['body']))

    def test_card_create_uses_shared_input_rules(self):
        schemas = json.loads((DOCS / 'openapi.json').read_text())['components']['schemas']
        card_input = schemas['CardInput']
        create = schemas['CardCreate']
        self.assertIn({'$ref': '#/components/schemas/CardInput'}, create.get('allOf', []))
        # Only the outer schema knows about id and is_personal.
        self.assertIsNot(card_input.get('additionalProperties'), False)
        self.assertIs(create['additionalProperties'], False)
        for field in card_input['properties']:
            self.assertEqual(create['properties'][field], {
                '$ref': f'#/components/schemas/CardInput/properties/{field}',
            })

    def test_url_rules_match_create_replace_merge_and_output(self):
        schemas = json.loads((DOCS / 'openapi.json').read_text())['components']['schemas']
        url = schemas['CardInput']['properties']['url']
        for name in ['Card', 'CardUpdate', 'CardMerge']:
            self.assertEqual(schemas[name]['properties']['url']['pattern'], url['pattern'])
        for valid, cases in [
            (True, ['', 'https://пример.рф:443/путь', 'http://[::1]:65535/', 'http://a/?q=10%25#@name']),
            (False, ['https://@example.org', 'http://a?q=10%', 'http://a?q=%GG', 'http://a|b/',
                     'http://a:-1/', 'https://a:+1', 'https://a:0x12/', 'http://a:65536/']),
        ]:
            for address in cases:
                self.assertEqual(bool(re.fullmatch(url['pattern'], address)), valid, address)

    def test_no_body_operations_explain_invalid_ids(self):
        spec = json.loads((DOCS / 'openapi.json').read_text())
        for path, methods in spec['paths'].items():
            for method, operation in methods.items():
                if 'requestBody' in operation or '400' not in operation['responses']:
                    continue
                with self.subTest(path=path, method=method):
                    key = operation['responses']['400']['$ref'].split('/')[-1]
                    media = spec['components']['responses'][key]['content']['application/json']
                    cases = ([media['example']] if 'example' in media else
                             [e['value'] for e in media['examples'].values()])
                    expected = set()
                    if '{id}' in path:
                        expected.add('Некорректный идентификатор визитки')
                    if '{stackId}' in path:
                        expected.add('Некорректный идентификатор стопки')
                    if path.endswith('/photo') and method == 'delete':
                        expected.add('Некорректная версия фотографии')
                    self.assertEqual({c['error']['message'] for c in cases}, expected)
                    self.assertEqual({c['error']['code'] for c in cases}, {'invalid_input'})
