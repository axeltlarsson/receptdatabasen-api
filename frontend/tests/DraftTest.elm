module DraftTest exposing (all)

import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Page.Recipe.Form as Form
import Test exposing (..)


all : Test
all =
    test "A draft of a recipe is the same after having been kept in the browser" <|
        \_ ->
            Decode.decodeString Form.draftDecoder draft
                |> Result.map (Form.encodeDraft >> Encode.encode 0)
                |> Expect.equal (Ok draft)


draft : String
draft =
    """{"title":"Gnocchi & \\"Cucumber\\"","description":"Två rader\\nmed 🥒","portions":6,"instructions":"1. Koka","ingredients":"- ½ gurka","tags":["sommar","Ulf"],"newTag":"vego","images":[{"url":"a.jpeg","url1600":"/images/sig/1600/a.jpeg"},{"url":"new.jpeg","url1600":null}]}"""
