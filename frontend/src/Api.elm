module Api exposing (ServerError(..), errorFromString, expectJsonWithBody, explain, httpStatus, viewRetry, viewServerError)

import Element exposing (Element, alignTop, column, el, fill, padding, paragraph, row, spacing, text, width)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input as Input
import Element.Region as Region
import FeatherIcons
import Html.Attributes
import Http exposing (Expect)
import Json.Decode as Decode exposing (Decoder)
import Palette



{--
  - This module is modeled after rtfeldman's elm-spa-example: https://github.com/rtfeldman/elm-spa-example/blob/master/src/Api.elm
  - However, it is only a start, I won't immediately follow his design, as I think it is slightly overkill for my use case
  - I essentially only have two "Endpoint":s so using that abstraction for me feels overkill: Login and Recipe
  - However, I do have some code that I need to share, and I put that here
--}


expectJsonWithBody : (Result ServerError a -> msg) -> Decoder a -> Expect msg
expectJsonWithBody toMsg decoder =
    Http.expectStringResponse toMsg <|
        \response ->
            case response of
                Http.BadUrl_ urll ->
                    Err (otherHttpError (Http.BadUrl urll) Nothing)

                Http.Timeout_ ->
                    Err (otherHttpError Http.Timeout Nothing)

                Http.NetworkError_ ->
                    Err (otherHttpError Http.NetworkError Nothing)

                Http.BadStatus_ { statusCode } body ->
                    case statusCode of
                        401 ->
                            Err Unauthorized

                        _ ->
                            Err (otherHttpError (Http.BadStatus statusCode) (Just body))

                Http.GoodStatus_ _ body ->
                    let
                        jsonBodyStr =
                            case body of
                                "" ->
                                    "{}"

                                j ->
                                    j
                    in
                    case Decode.decodeString decoder jsonBodyStr of
                        Ok value ->
                            Ok value

                        Err err ->
                            Err (otherHttpError (Http.BadBody (Decode.errorToString err)) (Just body))



{--
  - ServerError
  - I specifically care about Unauthorized case - then we want to redirect to /login
  - otherwise, I keep the type opaque, modules are expected to basically just pass it to
  - viewServerError, if they wish to display the error to user
  --}


type ServerError
    = Unauthorized
    | Error OtherError


type OtherError
    = OtherHttpError Http.Error (Maybe Body)
    | OtherErr String


otherHttpError : Http.Error -> Maybe Body -> ServerError
otherHttpError httpError body =
    Error (OtherHttpError httpError body)


errorFromString : String -> ServerError
errorFromString err =
    Error (OtherErr err)


type alias Body =
    String


httpStatus : ServerError -> Maybe Int
httpStatus error =
    case error of
        Error (OtherHttpError (Http.BadStatus code) _) ->
            Just code

        _ ->
            Nothing


{-| What went wrong, and the details for whoever has to fix it
-}
explain : ServerError -> ( String, String )
explain error =
    case error of
        Unauthorized ->
            ( "Du är inte inloggad.", "" )

        Error (OtherHttpError Http.NetworkError _) ->
            ( "Det gick inte att nå servern. Är du uppkopplad?", "" )

        Error (OtherHttpError Http.Timeout _) ->
            ( "Servern svarade inte i tid.", "" )

        Error (OtherHttpError (Http.BadStatus 413) _) ->
            ( "Filen är för stor.", "" )

        Error (OtherHttpError (Http.BadStatus code) body) ->
            ( "Något gick fel på servern.", String.fromInt code ++ " " ++ Maybe.withDefault "" body )

        Error (OtherHttpError (Http.BadBody details) _) ->
            ( "Något gick fel.", details )

        Error (OtherHttpError (Http.BadUrl details) _) ->
            ( "Något gick fel.", details )

        Error (OtherErr details) ->
            ( "Något gick fel.", details )


viewServerError : String -> ServerError -> Element msg
viewServerError prefix error =
    let
        ( explanation, details ) =
            explain error
    in
    row [ width fill, spacing 10, Region.announce ]
        [ el [ alignTop, Font.color Palette.red ] (FeatherIcons.alertTriangle |> FeatherIcons.toHtml [] |> Element.html)
        , column [ width fill, spacing 10 ]
            [ paragraph [ Font.heavy ] [ text prefix ]
            , paragraph [] [ text explanation ]
            , paragraph
                [ Font.family [ Font.typeface "Courier New", Font.monospace ]
                , Font.color Palette.grey
                , Element.htmlAttribute <| Html.Attributes.style "overflow-wrap" "anywhere"
                ]
                [ text (String.left 300 details) ]
            ]
        ]


viewRetry : String -> msg -> ServerError -> Element msg
viewRetry prefix retry error =
    column [ width fill, spacing 20, padding 10 ]
        [ viewServerError prefix error
        , Input.button [ Background.color Palette.green, Border.rounded 2, padding 10, Font.color Palette.white ]
            { onPress = Just retry, label = text "Försök igen" }
        ]
