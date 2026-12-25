port module Keys exposing (decoder, moveFocus)

import Json.Decode as Decode exposing (Decoder)


{-| Move the browser's focus with h, j, k, l, g or G among the elements that match the selector
-}
port moveFocus : { key : String, among : String, rows : Bool } -> Cmd msg


{-| Fails for shortcuts, and for what's written in a field
-}
decoder : Decoder String
decoder =
    let
        flag name =
            Decode.field name Decode.bool

        writes =
            Decode.oneOf
                [ Decode.map2 (\tag kind -> tag == "TEXTAREA" || tag == "INPUT" && kind /= "checkbox")
                    (Decode.at [ "target", "tagName" ] Decode.string)
                    (Decode.at [ "target", "type" ] Decode.string)

                -- the text editor on a phone
                , Decode.at [ "target", "isContentEditable" ] Decode.bool
                ]
    in
    Decode.map5
        (\key writing ctrl alt meta ->
            if ctrl || alt || meta || (writing && not (List.member key [ "Enter", "Escape" ])) then
                Decode.fail "not for us"

            else
                Decode.succeed key
        )
        (Decode.field "key" Decode.string)
        writes
        (flag "ctrlKey")
        (flag "altKey")
        (flag "metaKey")
        |> Decode.andThen identity
