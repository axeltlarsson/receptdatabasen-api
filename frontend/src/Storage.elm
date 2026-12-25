port module Storage exposing (load, loaded, save)

import Json.Decode as Decode
import Json.Encode as Encode


{-| Keep something in the browser by name, or null to remove it
-}
port save : ( String, Encode.Value ) -> Cmd msg


{-| The answer comes with `loaded`: null when there's nothing, and the age is in milliseconds
-}
port load : String -> Cmd msg


port loaded : ({ value : Decode.Value, age : Int } -> msg) -> Sub msg
