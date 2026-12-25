module Page.RecipeList exposing (Model, Msg, init, show, toSession, update, view)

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
import Route exposing (Route)
import Session exposing (Session)
import Task



-- MODEL


type alias Model =
    { session : Session

    -- Nothing until the first answer
    , recipes : Maybe (List (Recipe Preview))
    , problem : Maybe Api.ServerError
    , query : String
    }


init : Session -> Maybe String -> ( Model, Cmd Msg )
init session maybeQuery =
    let
        query =
            Maybe.withDefault "" maybeQuery
    in
    ( { session = session, recipes = Nothing, problem = Nothing, query = query }, fetch query )


fetch : String -> Cmd Msg
fetch query =
    if query == "" then
        Recipe.fetchMany (LoadedRecipes query)

    else
        Recipe.search (LoadedRecipes query) query



-- VIEW


view : Model -> { title : String, stickyContent : Element Msg, content : Element Msg }
view model =
    { title = "Recept"
    , stickyContent = Element.none
    , content =
        column [ Region.mainContent, spacing 20, width fill, padding 10 ]
            [ lazy viewSearchBox model.query
            , case ( model.problem, model.recipes ) of
                ( Just error, _ ) ->
                    Api.viewRetry "Kunde inte hämta recepten" ClickedTryAgain error

                ( Nothing, Nothing ) ->
                    Element.html Loading.animation

                ( Nothing, Just [] ) ->
                    paragraph [ padding 10 ] [ text ("Inga recept innehåller ”" ++ model.query ++ "”.") ]

                ( Nothing, Just _ ) ->
                    Element.none
            , wrappedRow [ centerX, spacing cardSpacing ]
                (List.map viewPreview (Maybe.withDefault [] model.recipes))
            ]
    }


viewSearchBox : String -> Element Msg
viewSearchBox query =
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
            , text = query
            , placeholder = Just placeholder
            , label = Input.labelHidden "sök recept"
            }
        , Input.button [ padding 10, Element.alignRight, Region.description "Rensa sökningen" ]
            { onPress = Just (SearchQueryEntered "")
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
    = -- with what was asked for
      LoadedRecipes String (Result Api.ServerError (List (Recipe Preview)))
    | SearchQueryEntered String
    | ClickedTryAgain
    | SetViewport


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        LoadedRecipes query result ->
            if query /= model.query then
                -- a late answer to an earlier search
                ( model, Cmd.none )

            else
                loaded result model

        SearchQueryEntered query ->
            -- `show` fetches when the address has changed
            ( { model | query = query }, Route.replaceUrl (Session.navKey model.session) (route query) )

        ClickedTryAgain ->
            ( { model | problem = Nothing }, fetch model.query )

        SetViewport ->
            ( model, Cmd.none )


loaded : Result Api.ServerError (List (Recipe Preview)) -> Model -> ( Model, Cmd Msg )
loaded result model =
    case result of
        Ok recipes ->
            ( { model | recipes = Just recipes, problem = Nothing }
            , case ( model.recipes, Session.viewport model.session ) of
                -- back to the same place in the list
                ( Nothing, Just { viewport } ) ->
                    setViewport viewport.x viewport.y

                _ ->
                    Cmd.none
            )

        Err Api.Unauthorized ->
            ( model, Route.pushUrl (Session.navKey model.session) (Route.Login (Just (route model.query))) )

        Err error ->
            ( { model | problem = Just error }, Cmd.none )


{-| When the list is already open
-}
show : Maybe String -> Model -> ( Model, Cmd Msg )
show maybeQuery model =
    let
        query =
            Maybe.withDefault "" maybeQuery
    in
    ( { model | query = query }, Cmd.batch [ fetch query, setViewport 0 0 ] )


setViewport : Float -> Float -> Cmd Msg
setViewport x y =
    Task.perform (\_ -> SetViewport) (Dom.setViewport x y)


route : String -> Route
route query =
    if query == "" then
        Route.RecipeList Nothing

    else
        Route.RecipeList (Just query)


toSession : Model -> Session
toSession model =
    model.session
