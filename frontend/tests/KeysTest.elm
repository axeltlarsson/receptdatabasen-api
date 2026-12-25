module KeysTest exposing (suite)

import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Keys
import Test exposing (Test, test)


suite : Test
suite =
    let
        press key target ctrl =
            Encode.object
                [ ( "key", Encode.string key )
                , ( "target", Encode.object target )
                , ( "ctrlKey", Encode.bool ctrl )
                , ( "altKey", Encode.bool False )
                , ( "metaKey", Encode.bool False )
                ]
                |> Decode.decodeValue Keys.decoder
                |> Result.toMaybe

        input kind =
            [ ( "tagName", Encode.string "INPUT" ), ( "type", Encode.string kind ) ]

        div editable =
            [ ( "tagName", Encode.string "DIV" ), ( "isContentEditable", Encode.bool editable ) ]
    in
    test "Keys count when nothing is being written, and Enter and Escape always" <|
        \_ ->
            Expect.equal [ Just "j", Just "j", Nothing, Nothing, Just "Enter", Just "Escape", Nothing ]
                [ press "j" (div False) False
                , press "j" (input "checkbox") False
                , press "j" (input "search") False
                , press "j" (div True) False
                , press "Enter" (input "search") False
                , press "Escape" (input "search") False
                , press "j" (div False) True
                ]
