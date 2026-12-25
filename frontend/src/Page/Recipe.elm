module Page.Recipe exposing (Model, Msg(..), init, subscriptions, toSession, update, view)

import Api
import Browser.Dom as Dom
import Dict exposing (Dict)
import Element
    exposing
        ( Element
        , alignBottom
        , alignLeft
        , alignTop
        , column
        , el
        , fill
        , height
        , padding
        , paddingXY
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
import Element.Events as Events
import Element.Font as Font
import Element.Input as Input
import Element.Lazy exposing (lazy2, lazy4, lazy5)
import Element.Region as Region
import FeatherIcons
import Html
import Html.Attributes
import Json.Decode as Decode
import Json.Encode as Encode
import Loading
import Page.Recipe.Ingredient as Ingredient
import Page.Recipe.Markdown as Markdown
import Palette
import Recipe exposing (Full, Recipe)
import Recipe.Slug as Slug exposing (Slug)
import Route
import Session exposing (Session)
import Storage
import Task



--- MODEL


type alias Model =
    { session : Session
    , slug : Slug
    , recipe : Status (Recipe Full)
    , checkboxStatus : Dict Int Bool
    , scaledPortions : Int
    , deletion : Deletion
    , listanExportStatus : ExportStatus String
    }


type ExportStatus a
    = NotStarted
    | AwaitingExport
    | ExportedList a
    | ExportFailed Api.ServerError


type Deletion
    = NotDeleting
    | AskingToDelete
    | Deleting
    | DeletionFailed Api.ServerError


type Status recipe
    = Loading
    | Loaded recipe
    | Failed Api.ServerError


init : Session -> Slug -> ( Model, Cmd Msg )
init session slug =
    case Session.recipe session slug of
        Just recipe ->
            ( { recipe = Loaded recipe
              , session = session
              , slug = slug
              , checkboxStatus = Dict.empty
              , scaledPortions = recipe |> Recipe.contents |> .portions
              , deletion = NotDeleting
              , listanExportStatus = NotStarted
              }
            , Cmd.batch [ resetViewport, Storage.load (cookingName slug) ]
            )

        Nothing ->
            ( { recipe = Loading
              , session = session
              , slug = slug
              , checkboxStatus = Dict.empty
              , scaledPortions = 0
              , deletion = NotDeleting
              , listanExportStatus = NotStarted
              }
            , Cmd.batch [ Recipe.fetch slug LoadedRecipe, resetViewport ]
            )


resetViewport : Cmd Msg
resetViewport =
    Task.perform (\_ -> SetViewport) (Dom.setViewport 0 0)



-- VIEW


view : Model -> { title : String, stickyContent : Element msg, content : Element Msg }
view model =
    let
        ui =
            case model.recipe of
                Loading ->
                    { title = "Laddar..."
                    , content = Element.html Loading.animation
                    }

                Failed err ->
                    { title = "Kunde inte hämta receptet"
                    , content =
                        if Api.httpStatus err == Just 406 then
                            paragraph [ padding 10 ] [ text "Receptet finns inte. Det kan ha bytt namn eller tagits bort." ]

                        else
                            Api.viewRetry "Kunde inte hämta receptet" ClickedTryAgain err
                    }

                Loaded recipe ->
                    let
                        { title } =
                            Recipe.metadata recipe
                    in
                    { title = Slug.toString title
                    , content =
                        viewRecipe model.listanExportStatus
                            model.deletion
                            recipe
                            model.checkboxStatus
                            model.scaledPortions
                            (Session.device model.session)
                    }
    in
    { title = ui.title
    , stickyContent = Element.none
    , content =
        column [ Region.mainContent, width fill ] [ ui.content ]
    }


phoneLayout : Element.Device -> Bool
phoneLayout { class, orientation } =
    case ( class, orientation ) of
        ( Element.Phone, Element.Portrait ) ->
            True

        _ ->
            False


tabletOrSmaller : Element.Device -> Bool
tabletOrSmaller { class, orientation } =
    case ( class, orientation ) of
        ( Element.Phone, Element.Portrait ) ->
            True

        ( Element.Tablet, Element.Portrait ) ->
            True

        _ ->
            False


paddingPx : Element.Device -> Int
paddingPx device =
    if phoneLayout device then
        10

    else
        30


viewRecipe : ExportStatus String -> Deletion -> Recipe Full -> Dict Int Bool -> Int -> Element.Device -> Element Msg
viewRecipe listanExportStatus deletion recipe checkboxStatus scaledPortions device =
    let
        { title, description, images } =
            Recipe.metadata recipe

        image =
            List.head images |> Maybe.map .url1600

        { portions, ingredients, instructions, tags } =
            Recipe.contents recipe

        responsiveLayout =
            if phoneLayout device then
                -- the ingredients first
                List.reverse >> column [ width fill, spacing 30 ]

            else
                row [ width fill, spacing 60 ]
    in
    column [ width fill, spacing 30 ]
        [ lazy5 viewHeader (Slug.toString title) tags description image device
        , lazy2 column
            [ width fill, padding <| paddingPx device, spacing 40 ]
            [ responsiveLayout
                [ lazy4 viewInstructions instructions checkboxStatus (scaledPortions /= portions) portions
                , lazy4 viewIngredients ingredients scaledPortions portions listanExportStatus
                ]
            , viewButtons deletion
            ]
        ]


viewHeader : String -> List String -> Maybe String -> Maybe String -> Element.Device -> Element Msg
viewHeader title tags description imageUrl device =
    let
        background =
            imageUrl
                |> Maybe.map Background.image
                |> Maybe.withDefault (Background.color Palette.white)
    in
    if tabletOrSmaller device then
        column [ width fill, height <| Element.px 600 ]
            [ Element.el
                [ width fill
                , height fill
                , background
                ]
                (column
                    [ alignBottom
                    , Element.behindContent <|
                        el [ width fill, height fill, floorFade ] Element.none
                    , padding <| paddingPx device
                    , spacing 20
                    , width fill
                    ]
                    [ viewTitle title
                    ]
                )
            , column
                [ paddingXY (paddingPx device) 20
                , width (fill |> Element.maximum 800)
                , spacing 20
                ]
                [ viewTags tags
                , viewDescription description
                ]
            ]

    else
        row [ width fill, Border.glow Palette.lightGrey 0.5 ]
            [ column [ height (fill |> Element.minimum 400), width fill, alignBottom, spacing 20, paddingXY (paddingPx device) 20 ]
                [ paragraph (Palette.wrapTitle ++ [ Region.heading 1, Font.size Palette.xxLarge, Font.heavy ]) [ text title ]
                , viewTags tags
                , viewDescription description
                ]
            , el [ spacing 0, padding 0, width fill, height fill, background ] Element.none
            ]


floorFade : Element.Attribute msg
floorFade =
    Background.gradient
        { angle = pi -- down
        , steps =
            [ rgba255 0 0 0 0
            , rgba255 0 0 0 0.2
            , rgba255 0 0 0 0.2
            ]
        }


viewTitle : String -> Element Msg
viewTitle title =
    paragraph
        (Palette.wrapTitle
            ++ [ Region.heading 1
               , Font.size Palette.xxLarge
               , Font.color Palette.white
               , Palette.textShadow
               , width (fill |> Element.maximum 800)
               ]
        )
        [ text title ]


viewTags : List String -> Element Msg
viewTags tags =
    let
        viewTag tag =
            el
                [ Background.color Palette.lavenderBlush
                , Font.color Palette.nearBlack
                , Border.rounded 2
                , padding 10
                ]
                (text tag)
    in
    wrappedRow
        [ spacing 10 ]
        (List.map viewTag tags)


viewDescription : Maybe String -> Element Msg
viewDescription description =
    let
        overflowWrap =
            Element.htmlAttribute <| Html.Attributes.style "overflow-wrap" "anywhere"
    in
    description
        |> Maybe.map
            (String.split "\n"
                >> List.map text
                >> List.map List.singleton
                >> List.map
                    (paragraph
                        [ Font.light, width fill, overflowWrap ]
                    )
                >> column [ spacing 10 ]
            )
        |> Maybe.withDefault Element.none


viewInstructions : String -> Dict Int Bool -> Bool -> Int -> Element Msg
viewInstructions instructions checkboxStatus isScaled portions =
    column [ alignTop, alignLeft, width fill, spacing 20, Font.color Palette.nearBlack ]
        [ el [ Region.heading 2, Font.size Palette.xLarge ] (text "Gör så här")
        , el [ Font.light ] (Element.html (Html.node "keep-awake" [] []))
        , if isScaled then
            paragraph [ Font.light ] [ text ("Stegen är skrivna för " ++ portionsText portions ++ ".") ]

          else
            Element.none
        , paragraph [] [ viewMarkdown 1 True instructions checkboxStatus ]
        , if Dict.values checkboxStatus |> List.any identity then
            Input.button [ Font.light, Font.underline, paddingXY 0 10 ]
                { onPress = Just ClickedUntickAll, label = text "Avmarkera alla" }

          else
            Element.none
        ]


viewIngredients : String -> Int -> Int -> ExportStatus String -> Element Msg
viewIngredients ingredients scaledPortions originalPortions listanExportStatus =
    column [ alignTop, width fill ]
        [ column [ spacing 20 ]
            [ el [ Region.heading 2, Font.size Palette.xLarge ] (text "Ingredienser")
            , viewPortions scaledPortions originalPortions
            , column [] [ viewMarkdown (toFloat scaledPortions / toFloat originalPortions) False ingredients Dict.empty ]
            , viewAddToShoppingList listanExportStatus
            ]
        ]


viewAddToShoppingList : ExportStatus String -> Element Msg
viewAddToShoppingList listanExportStatus =
    case listanExportStatus of
        NotStarted ->
            Input.button
                [ Background.color Palette.blush
                , Border.rounded 3
                , padding 10
                , Font.color Palette.white
                , Element.mouseOver [ Border.glow Palette.lightGrey 3 ]
                ]
                { onPress = Just ClickedAddToShoppingList
                , label = row [ spacing 10 ] [ wrapIcon FeatherIcons.shoppingCart, text "Lägg till i listan" ]
                }

        AwaitingExport ->
            Input.button
                [ Background.color Palette.blush
                , Border.rounded 3
                , padding 10
                , Font.color Palette.white
                ]
                { onPress = Nothing
                , label = row [ spacing 10 ] [ wrapIcon FeatherIcons.loader, text "Lägger till i listan..." ]
                }

        ExportedList name ->
            row
                [ Background.color Palette.green
                , Border.rounded 3
                , padding 10
                , spacing 10
                , Font.color Palette.white
                ]
                [ wrapIcon FeatherIcons.check, row [] [ text "Tillagd i listan ", el [ Font.italic ] (text name), text " ✨" ] ]

        ExportFailed err ->
            Api.viewRetry "Kunde inte lägga till i listan" ClickedAddToShoppingList err


wrapIcon : FeatherIcons.Icon -> Element msg
wrapIcon icon =
    el [ Element.centerX ]
        (icon |> FeatherIcons.withSize 26 |> FeatherIcons.withStrokeWidth 1 |> FeatherIcons.toHtml [] |> Element.html)


viewPortions : Int -> Int -> Element Msg
viewPortions scaledPortions portions =
    let
        decrementButton =
            Input.button
                [ Border.rounded 22, padding 9, Region.description "Färre portioner" ]
                { onPress = Just DecrementPortions
                , label = wrapIcon FeatherIcons.minusCircle
                }

        incrementButton =
            Input.button
                [ Border.rounded 22, padding 9, Region.description "Fler portioner" ]
                { onPress = Just IncrementPortions
                , label = wrapIcon FeatherIcons.plusCircle
                }

        scaledAttrs =
            if portions /= scaledPortions then
                [ Font.underline
                , Font.bold
                ]

            else
                []
    in
    row [ Element.moveLeft 9 ]
        [ decrementButton
        , row [ Events.onClick ResetPortions, Element.pointer, Element.centerX, width (Element.px 115) ]
            [ el (List.append [ Element.centerX ] scaledAttrs) <| text (portionsText scaledPortions)
            ]
        , incrementButton
        ]


portionsText : Int -> String
portionsText portions =
    if portions > 1 then
        String.fromInt portions ++ " portioner"

    else
        String.fromInt portions ++ " portion"


viewMarkdown : Float -> Bool -> String -> Dict Int Bool -> Element Msg
viewMarkdown scale alwaysTaskList contents checkboxStatus =
    let
        rendered =
            if alwaysTaskList then
                Markdown.renderWithTaskList contents checkboxStatus ClickedCheckbox

            else
                Markdown.renderWithMapping contents (Ingredient.scale scale) ClickedCheckbox
    in
    case rendered of
        Ok md ->
            column [ width fill, spacing 10, Font.light ]
                md

        Err err ->
            column [ width fill, Font.light ]
                [ text err ]


{-| "Avbryt" takes the place of "Radera", so that a double tap doesn't delete the recipe
-}
viewButtons : Deletion -> Element Msg
viewButtons deletion =
    let
        button color icon label onPress =
            Input.button
                [ Background.color color
                , Border.rounded 3
                , padding 10
                , Font.color Palette.white
                , Element.mouseOver [ Border.glow Palette.lightGrey 3 ]
                ]
                { onPress = onPress
                , label = row [ spacing 10 ] [ wrapIcon icon, text label ]
                }

        editButton =
            button (Element.rgb255 247 146 86) FeatherIcons.edit "Ändra" (Just ClickedEdit)

        redButton =
            button Palette.pictorialCarmine

        buttons =
            wrappedRow [ spacing 20 ]
    in
    case deletion of
        NotDeleting ->
            buttons [ editButton, redButton FeatherIcons.trash "Radera" (Just ClickedDelete) ]

        AskingToDelete ->
            buttons
                [ editButton
                , button Palette.grey FeatherIcons.x "Avbryt" (Just ClickedCancelDelete)
                , redButton FeatherIcons.alertTriangle "Radera för gott" (Just ClickedConfirmedDelete)
                ]

        Deleting ->
            buttons [ editButton, redButton FeatherIcons.loader "Raderar..." Nothing ]

        DeletionFailed error ->
            column [ width fill, spacing 20 ]
                [ buttons [ editButton, redButton FeatherIcons.trash "Radera" (Just ClickedDelete) ]
                , Api.viewServerError "Receptet är inte raderat" error
                ]



-- UPDATE


type Msg
    = LoadedRecipe (Result Api.ServerError (Recipe Full))
    | ClickedCheckbox Int Bool
    | ClickedUntickAll
    | GotCooking { value : Decode.Value, age : Int }
    | ClickedTryAgain
    | ClickedDelete
    | ClickedConfirmedDelete
    | ClickedCancelDelete
    | ClickedEdit
    | ClickedAddToShoppingList
    | ExportedToShoppingList (Result Api.ServerError String)
    | DecrementPortions
    | IncrementPortions
    | ResetPortions
    | Deleted (Result Api.ServerError ())
    | SetViewport


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        LoadedRecipe (Ok recipe) ->
            ( { model
                | recipe = Loaded recipe
                , session = Session.addRecipe recipe model.session
                , scaledPortions =
                    recipe
                        |> Recipe.contents
                        |> .portions
              }
            , Storage.load (cookingName model.slug)
            )

        LoadedRecipe (Err error) ->
            case error of
                Api.Unauthorized ->
                    let
                        route =
                            Route.Login (Just (Route.Recipe model.slug))
                    in
                    ( model, Route.pushUrl (Session.navKey (toSession model)) route )

                _ ->
                    ( { model | recipe = Failed error }, Cmd.none )

        ClickedCheckbox idx checked ->
            keepCooking { model | checkboxStatus = Dict.insert idx checked model.checkboxStatus }

        ClickedUntickAll ->
            keepCooking { model | checkboxStatus = Dict.empty }

        GotCooking { value, age } ->
            case ( Decode.decodeValue cookingDecoder value, age < twoDays ) of
                ( Ok continue, True ) ->
                    ( continue model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        ClickedTryAgain ->
            ( { model | recipe = Loading }, Recipe.fetch model.slug LoadedRecipe )

        ClickedDelete ->
            ( { model | deletion = AskingToDelete }, Cmd.none )

        ClickedConfirmedDelete ->
            case model.recipe of
                Loaded recipe ->
                    ( { model | deletion = Deleting }, Recipe.delete (Recipe.slug recipe) Deleted )

                _ ->
                    ( model, Cmd.none )

        ClickedCancelDelete ->
            ( { model | deletion = NotDeleting }, Cmd.none )

        ClickedEdit ->
            case model.recipe of
                Loaded recipe ->
                    let
                        newRoute =
                            Route.EditRecipe (Recipe.slug recipe)
                    in
                    ( model, Route.pushUrl (Session.navKey model.session) newRoute )

                _ ->
                    ( model, Cmd.none )

        ClickedAddToShoppingList ->
            -- call /export_to_shopping_list with POST body containing the ingredients
            case model.recipe of
                Loaded recipe ->
                    ( { model | listanExportStatus = AwaitingExport }
                    , Recipe.exportToShoppingList (Recipe.contents recipe).ingredients ExportedToShoppingList
                    )

                _ ->
                    ( model, Cmd.none )

        ExportedToShoppingList (Ok name) ->
            ( { model | listanExportStatus = ExportedList name }, Cmd.none )

        ExportedToShoppingList (Err error) ->
            ( { model | listanExportStatus = ExportFailed error }, Cmd.none )

        DecrementPortions ->
            keepCooking { model | scaledPortions = max (model.scaledPortions - 1) 1 }

        IncrementPortions ->
            keepCooking { model | scaledPortions = min (model.scaledPortions + 1) 100 }

        ResetPortions ->
            case model.recipe of
                Loaded recipe ->
                    let
                        portions =
                            recipe |> Recipe.contents |> .portions
                    in
                    keepCooking { model | scaledPortions = portions }

                _ ->
                    ( model, Cmd.none )

        Deleted (Ok _) ->
            ( model
            , Route.RecipeList Nothing
                |> Route.replaceUrl (Session.navKey model.session)
            )

        Deleted (Err error) ->
            ( { model | deletion = DeletionFailed error }, Cmd.none )

        SetViewport ->
            ( model, Cmd.none )



-- COOKING


cookingName : Slug -> String
cookingName slug =
    "cooking " ++ Slug.toString slug


{-| So that the phone can be used for other things while you cook
-}
keepCooking : Model -> ( Model, Cmd Msg )
keepCooking model =
    let
        portions =
            case model.recipe of
                Loaded recipe ->
                    if model.scaledPortions == (Recipe.contents recipe).portions then
                        Encode.null

                    else
                        Encode.int model.scaledPortions

                _ ->
                    Encode.null
    in
    ( model
    , Storage.save
        ( cookingName model.slug
        , Encode.object
            [ ( "portions", portions )
            , ( "ticked", Dict.filter (\_ ticked -> ticked) model.checkboxStatus |> Dict.keys |> Encode.list Encode.int )
            ]
        )
    )


cookingDecoder : Decode.Decoder (Model -> Model)
cookingDecoder =
    Decode.map2
        (\portions ticked model ->
            { model
                | scaledPortions = Maybe.withDefault model.scaledPortions portions
                , checkboxStatus = Dict.fromList (List.map (\idx -> ( idx, True )) ticked)
            }
        )
        (Decode.field "portions" (Decode.nullable Decode.int))
        (Decode.field "ticked" (Decode.list Decode.int))


twoDays : Int
twoDays =
    2 * 24 * 60 * 60 * 1000


subscriptions : Model -> Sub Msg
subscriptions _ =
    Storage.loaded GotCooking



-- EXPORT


toSession : Model -> Session
toSession model =
    model.session
