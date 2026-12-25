port module Storage exposing (load, loaded, save)

import Json.Decode as Decode
import Json.Encode as Encode


{-| Keep something in the browser by name, or null to remove it
-}
port save : ( String, Encode.Value ) -> Cmd msg


{-| The answer comes with `loaded`, and is null when there's nothing
-}
port load : String -> Cmd msg


port loaded : (Decode.Value -> msg) -> Sub msg
