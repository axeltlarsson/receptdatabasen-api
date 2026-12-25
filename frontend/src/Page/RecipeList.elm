module Page.RecipeList exposing (Model, Msg, Status, init, toSession, update, view)

import Api
import Browser.Dom as Dom
import Element
    exposing
        ( Element
        , centerX
        , column
        , el
        , fill
        , height
        , padding
        , paragraph
        , rgba255
        , row
        , spacing
        , text
        , width
        , wrappedRow
        )
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input as Input
import Element.Lazy exposing (lazy, lazy2)
import Element.Region as Region
import FeatherIcons
import Html
import Html.Attributes
import Loading
import Palette
import Recipe exposing (Preview, Recipe)
import Recipe.Slug as Slug
import Route
import Session exposing (Session)
import Task



-- MODEL


type alias Model =
    { session : Session, recipes : Status (List (Recipe Preview)), query : String }


type Status recipes
    = Loading
    | Loaded recipes
    | Failed Api.ServerError


init : Session -> Maybe String -> ( Model, Cmd Msg )
init session query =
    ( { session = session
      , recipes = Loading
      , query = Maybe.withDefault "" query
      }
    , case query of
        Nothing ->
            Recipe.fetchMany LoadedRecipes

        Just q ->
            search session q
    )



-- VIEW


view : Model -> { title : String, stickyContent : Element Msg, content : Element Msg }
view model =
    case model.recipes of
        Loading ->
            { title = "Recept"
            , stickyContent = Element.none
            , content = Element.html Loading.animation
            }

        Failed err ->
            { title = "Kunde ej ladda in recept"
            , stickyContent = Element.none
            , content =
                column [ Region.mainContent, spacing 20, width fill, padding 10 ]
                    [ Api.viewServerError "Kunde ej ladda in recept" err ]
            }

        Loaded recipes ->
            { title = "Recept"
            , stickyContent = Element.none
            , content =
                column [ Region.mainContent, spacing 20, width fill, padding 10 ]
                    [ lazy viewSearchBox model
                    , wrappedRow [ centerX, spacing cardSpacing ]
                        (List.map viewPreview recipes)
                    ]
            }


viewSearchBox : Model -> Element Msg
viewSearchBox model =
    let
        placeholder =
            Input.placeholder []
                (row []
                    [ --FeatherIcons.search |> FeatherIcons.toHtml [] |> Element.html
                      text " Sök recept"
                    ]
                )

        xIcon =
            FeatherIcons.x |> FeatherIcons.toHtml [] |> Element.html
    in
    row [ Border.width 1, Border.rounded 3, Border.color Palette.lightGrey, width fill ]
        [ Input.search
            [ Element.htmlAttribute (Html.Attributes.attribute "id" "search-box")
            , Border.width 0
            , width fill
            ]
            { onChange = SearchQueryEntered
            , text = model.query
            , placeholder = Just placeholder
            , label = Input.labelHidden "sök recept"
            }
        , Input.button [ padding 10, Element.alignRight, Region.description "Rensa sökningen" ]
            { onPress = Just ClearSearch
            , label = xIcon
            }
        ]


imageWidths : { min : Int, max : Int }
imageWidths =
    -- N.B! the server needs to send the appropriate signed image URL
    -- in this case based on the width of 1496, if you change this
    -- you need to change the size param to calculate_signature on the PostgREST server
    let
        pagePadding =
            10

        max =
            768 - pagePadding * 2
    in
    -- iPad width: 768 - page padding x 2 = 748 => one recipe will fill the width on an iPad at most
    -- minimum: max - 10 for the spacing between recipes x 1/2 for good proportions
    { max = max
    , min = floor ((max - pagePadding) / 2)
    }


cardSpacing : Int
cardSpacing =
    10


{-| Element.minimum, but never wider than the screen. The spacing is a margin on the cards, so it doesn't count
-}
cardMinWidth : Element.Attribute msg
cardMinWidth =
    Element.htmlAttribute <|
        Html.Attributes.style "min-width"
            ("min(100% - " ++ String.fromInt cardSpacing ++ "px, " ++ String.fromInt imageWidths.min ++ "px)")


viewPreview : Recipe Preview -> Element Msg
viewPreview recipe =
    let
        { title, description, images } =
            Recipe.metadata recipe

        titleStr =
            Slug.toString title

        imageUrl =
            List.head images
                |> Maybe.map .url1496
    in
    lazy2 column
        [ width (fill |> Element.maximum imageWidths.max)
        , cardMinWidth
        , height <| Element.px 400
        , Palette.cardShadow1
        , Palette.cardShadow2
        , Border.rounded 2
        ]
        [ Element.link [ height fill, width fill ]
            { url = Route.toString (Route.Recipe title)
            , label =
                column [ height fill, width fill ]
                    [ viewHeader titleStr imageUrl
                    , viewDescription description
                    ]
            }
        ]


viewHeader : String -> Maybe String -> Element Msg
viewHeader title imageUrl =
    let
        photo url =
            Element.html <|
                Html.img
                    -- loading before src, or Safari fetches every photo at once
                    [ Html.Attributes.attribute "loading" "lazy"
                    , Html.Attributes.src url
                    , Html.Attributes.alt ""
                    , Html.Attributes.attribute "style" "width: 100%; height: 100%; object-fit: cover; border-radius: 2px"
                    ]
                    []
    in
    column [ width fill, height fill, Border.rounded 2 ]
        [ Element.el
            [ width fill
            , height fill
            , Element.behindContent (imageUrl |> Maybe.map photo |> Maybe.withDefault Element.none)
            ]
            (el
                [ Element.behindContent <|
                    el
                        [ width fill
                        , height fill
                        , floorFade
                        ]
                        Element.none
                , width fill
                , height fill
                ]
                (column [ Element.alignBottom ]
                    [ paragraph
                        (Palette.wrapTitle
                            ++ [ Region.heading 2
                               , Font.medium
                               , Font.color Palette.white
                               , Palette.textShadow
                               , Font.size Palette.medium
                               , padding 20
                               ]
                        )
                        [ text title ]
                    ]
                )
            )
        ]


floorFade : Element.Attribute msg
floorFade =
    Background.gradient
        { angle = pi -- down
        , steps =
            [ rgba255 0 0 0 0
            , rgba255 0 0 0 0.2
            ]
        }


takeWordsUntilCharLimit : Int -> List String -> List String
takeWordsUntilCharLimit limit words =
    let
        f : String -> List String -> List String
        f w ws =
            if (String.join " " >> String.length) (List.append ws [ w ]) < limit then
                List.append ws [ w ]

            else
                ws
    in
    List.foldl f [] words


shorten : Int -> String -> String
shorten limit str =
    let
        append x y =
            -- String.append is weird, so need to switch args
            y ++ x
    in
    if String.length str <= limit then
        str

    else
        takeWordsUntilCharLimit limit (str |> String.trim |> String.words)
            |> String.join " "
            |> append "..."


viewDescription : Maybe String -> Element Msg
viewDescription description =
    Maybe.withDefault Element.none <|
        Maybe.map
            (shorten 147
                >> text
                >> el
                    [ Font.hairline
                    , Font.color Palette.nearBlack
                    , Element.htmlAttribute <| Html.Attributes.style "overflow-wrap" "anywhere"
                    ]
                >> List.singleton
                >> paragraph [ padding 20, Element.alignBottom ]
            )
            description



-- UPDATE


type Msg
    = LoadedRecipes (Result Api.ServerError (List (Recipe Preview)))
    | SearchQueryEntered String
    | ClearSearch
    | SetViewport


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        LoadedRecipes (Ok recipes) ->
            let
                setViewportFromSession session =
                    Session.viewport session
                        |> Maybe.map
                            (\{ viewport } ->
                                [ Task.perform (\_ -> SetViewport) (Dom.setViewport viewport.x viewport.y) ]
                            )
                        |> Maybe.withDefault []
                        |> Cmd.batch
            in
            ( { model | recipes = Loaded recipes }
            , setViewportFromSession model.session
            )

        LoadedRecipes (Err error) ->
            case error of
                Api.Unauthorized ->
                    ( model
                    , Route.Login
                        (if model.query == "" then
                            Nothing

                         else
                            Just (Route.RecipeList (Just model.query))
                        )
                        |> Route.pushUrl (Session.navKey (toSession model))
                    )

                _ ->
                    ( { model | recipes = Failed error }, Cmd.none )

        SearchQueryEntered "" ->
            ( { model | query = "" }, Recipe.fetchMany LoadedRecipes )

        SearchQueryEntered query ->
            ( { model | query = query }, search model.session query )

        ClearSearch ->
            ( { model | query = "" }
            , Cmd.batch
                [ Recipe.fetchMany LoadedRecipes
                , Route.replaceUrl (Session.navKey (toSession model)) (Route.RecipeList Nothing)
                ]
            )

        SetViewport ->
            ( model, Cmd.none )


search : Session -> String -> Cmd Msg
search session query =
    Cmd.batch
        [ Route.RecipeList (Just query)
            |> Route.replaceUrl (Session.navKey session)
        , Recipe.search LoadedRecipes query
        ]


toSession : Model -> Session
toSession model =
    model.session
