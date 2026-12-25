module Recipe.Slug exposing (Slug(..), decoder, toString, urlParser)

import Json.Decode as Decode exposing (Decoder)
import Url
import Url.Parser exposing (Parser)



-- TYPES


{-| A recipe's title as it is, never percent-encoded. That's done where an address is made
-}
type Slug
    = Slug String



-- CREATE


urlParser : Parser (Slug -> a) a
urlParser =
    Url.Parser.custom "SLUG" (Url.percentDecode >> Maybe.map Slug)


decoder : Decoder Slug
decoder =
    Decode.map Slug Decode.string



-- TRANSFORM


toString : Slug -> String
toString (Slug str) =
    str
