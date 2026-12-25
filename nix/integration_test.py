import json

server.wait_for_unit("receptdatabasen.service")
server.wait_for_open_port(8081, timeout=60)

rest = "http://localhost:8081/rest"
curl = "curl --fail-with-body --silent --show-error --cookie jar --cookie-jar jar"


def login(password):
    data = json.dumps({"user_name": "alice", "password": password})
    return f"{curl} --json '{data}' {rest}/login"


with subtest("only people with an account get in"):
    server.fail(f"{curl} {rest}/recipes")
    server.fail(login("wrong"))
    me = json.loads(server.succeed(login("pass")))["me"]
    assert me["user_name"] == "alice", me

with subtest("recipes can be read and found"):
    recipes = json.loads(server.succeed(f"{curl} {rest}/recipes?select=title"))
    assert "Fläskpannkaka i ugn" in [r["title"] for r in recipes], recipes
    found = json.loads(
        server.succeed(f"{curl} {rest}/rpc/search?search_query=pannkaka")
    )
    assert found, "nothing found"

with subtest("a photo can be uploaded, and shown in a suitable size"):
    image = json.loads(
        server.succeed(
            f"{curl} --header 'Content-Type: image/png' --data-binary @{photo} http://localhost:8081/images/upload"
        )
    )["image"]
    data = json.dumps({"images": [{"url": image["url"]}]})
    recipe = json.loads(
        server.succeed(
            f"{curl} --request PATCH --header 'Prefer: return=representation' --json '{data}' '{rest}/recipes?title=eq.Fl%C3%A4skpannkaka%20i%20ugn'"
        )
    )[0]
    shown = f"http://localhost:8081{recipe['images'][0]['urlCard']}"
    for kind in ["avif", "jpeg"]:
        assert f"image/{kind}" == server.succeed(
            f"{curl} --header 'Accept: image/{kind}' --output /dev/null --write-out '%{{content_type}}' {shown}"
        )

with subtest("ingredients can be sent to the shopping list"):
    server.wait_for_open_port(9000, timeout=30)
    data = json.dumps({"ingredients": ["2 dl mjölk"]})
    assert "Veckohandling" in server.succeed(
        f"{curl} --json '{data}' http://localhost:8081/export_to_list"
    )
    assert "mjölk" in server.succeed("journalctl -u listan -o cat")

with subtest("the frontend is there"):
    assert "<title>Receptdatabasen" in server.succeed(f"{curl} http://localhost:8081/")

with subtest("passkeys work"):
    print(server.succeed(f"{passkeys} 2>&1"))

with subtest("everything is still there after a restart"):
    server.succeed("systemctl restart postgresql.service receptdatabasen.service")
    server.wait_until_succeeds(f"{curl} {rest}/recipes?select=title", timeout=30)
