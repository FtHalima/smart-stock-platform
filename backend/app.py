import json
from pathlib import Path

from starlette.applications import Starlette
from starlette.responses import JSONResponse
from starlette.routing import Route


CATALOGUE = Path(__file__).with_name("produits_demo.json")


async def lister_produits(request):
    produits = json.loads(CATALOGUE.read_text(encoding="utf-8"))
    return JSONResponse(produits)


app = Starlette(
    routes=[
        Route("/produits", lister_produits, methods=["GET"]),
    ]
)