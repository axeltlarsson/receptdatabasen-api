module Page.Recipe.Form exposing (Model, Msg(..), draftDecoder, encodeDraft, fromRecipe, init, portMsg, subscriptions, update, view)

import Api
import Dict exposing (Dict)
import Element
    exposing
        ( Element
        , alignBottom
        , alignLeft
        , alignRight
        , alpha
        , centerX
        , centerY
        , column
        , el
        , fill
        , height
        , mouseOver
        , padding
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
import Element.Region as Region
import FeatherIcons
import File exposing (File)
import File.Select as Select
import Form exposing (errorBorder, onEnter, validateSingle, viewValidationError)
import Html
import Html.Attributes
import Http
import Json.Decode as Decode
import Json.Encode as Encode
import Page.Recipe.Markdown as Markdown
import Palette
import Recipe
import Recipe.Slug as Slug
import Set
import String.Verify
import Task
import Verify



-- MODEL


type alias RecipeForm =
    { title : String
    , titleValidationActive : Bool
    , description : String
    , descriptionValidationActive : Bool
    , portions : Int
    , instructions : String
    , instructionsValidationActive : Bool
    , ingredients : String
    , ingredientsValidationActive : Bool
    , tags : List String
    , newTagInput : String
    , tagValidationActive : Bool
    , images : Dict Int UploadStatus
    , imagesValidationActive : Bool
    , tooManyFilesError : Bool
    , formValidationStatus : ValidationStatus
    }


type UploadStatus
    = UrlEncoding File
    | InProgress File Base64Url UploadProgress
    | Failed File Base64Url Api.ServerError
    | Done (Maybe Base64Url) ImageUrl -- Nothing for Base64Url if fetched from server (fromRecipe)


type alias UploadProgress =
    { sent : Int, size : Int }


type alias ImageUrl =
    -- url1600 comes from the server with the recipe, so a new image doesn't have it until the recipe is saved
    { url : String, maybeUrl1600 : Maybe String }


type alias Base64Url =
    String


type ValidationStatus
    = NotActivated
    | Invalid
    | Valid


type alias Model =
    { form : RecipeForm
    }


init : Model
init =
    { form = initialForm
    }


initialForm : RecipeForm
initialForm =
    { title = ""
    , titleValidationActive = False
    , description = ""
    , descriptionValidationActive = False
    , portions = 4
    , instructions = ""
    , instructionsValidationActive = False
    , ingredients = ""
    , ingredientsValidationActive = False
    , tags = []
    , newTagInput = ""
    , tagValidationActive = False
    , images = Dict.empty
    , imagesValidationActive = False
    , tooManyFilesError = False
    , formValidationStatus = NotActivated
    }


fromRecipe : Recipe.Recipe Recipe.Full -> Model
fromRecipe recipe =
    let
        { title, description, images } =
            Recipe.metadata recipe

        { instructions, tags, portions, ingredients } =
            Recipe.contents recipe
    in
    { form =
        { initialForm
            | title = Slug.toString title
            , description = Maybe.withDefault "" description
            , portions = portions
            , instructions = instructions
            , ingredients = ingredients
            , tags = tags

            -- We need the original url to re-upload when editing, and the 1600 one to actually display the image
            , images =
                List.indexedMap
                    (\i { url, url1600 } ->
                        ( i, Done Nothing { url = url, maybeUrl1600 = Just url1600 } )
                    )
                    images
                    |> Dict.fromList
        }
    }



-- DRAFT


{-| What's kept in the browser until the recipe is saved: everything except images that aren't uploaded yet
-}
encodeDraft : Model -> Encode.Value
encodeDraft { form } =
    let
        encodeImage status =
            case status of
                Done _ { url, maybeUrl1600 } ->
                    Just <|
                        Encode.object
                            [ ( "url", Encode.string url )
                            , ( "url1600", maybeUrl1600 |> Maybe.map Encode.string |> Maybe.withDefault Encode.null )
                            ]

                _ ->
                    Nothing
    in
    Encode.object
        [ ( "title", Encode.string form.title )
        , ( "description", Encode.string form.description )
        , ( "portions", Encode.int form.portions )
        , ( "instructions", Encode.string form.instructions )
        , ( "ingredients", Encode.string form.ingredients )
        , ( "tags", Encode.list Encode.string form.tags )
        , ( "newTag", Encode.string form.newTagInput )
        , ( "images", Encode.list identity (List.filterMap encodeImage (Dict.values form.images)) )
        ]


draftDecoder : Decode.Decoder Model
draftDecoder =
    Decode.map8
        (\title description portions instructions ingredients tags newTag images ->
            { form =
                { initialForm
                    | title = title
                    , description = description
                    , portions = portions
                    , instructions = instructions
                    , ingredients = ingredients
                    , tags = tags
                    , newTagInput = newTag
                    , images = images |> List.indexedMap Tuple.pair |> Dict.fromList
                }
            }
        )
        (Decode.field "title" Decode.string)
        (Decode.field "description" Decode.string)
        (Decode.field "portions" Decode.int)
        (Decode.field "instructions" Decode.string)
        (Decode.field "ingredients" Decode.string)
        (Decode.field "tags" (Decode.list Decode.string))
        (Decode.field "newTag" Decode.string)
        (Decode.field "images"
            (Decode.list
                (Decode.map2 (\url url1600 -> Done Nothing { url = url, maybeUrl1600 = url1600 })
                    (Decode.field "url" Decode.string)
                    (Decode.field "url1600" (Decode.nullable Decode.string))
                )
            )
        )


subscriptions : Model -> Sub Msg
subscriptions { form } =
    Dict.keys form.images
        |> List.map (\idx -> Http.track ("image" ++ String.fromInt idx) (GotImageUploadProgress idx))
        |> Sub.batch



-- VIEW


view : Bool -> Model -> Element Msg
view saving { form } =
    column [ width (fill |> Element.maximum 700), centerX, spacing 20, padding 10, Font.extraLight ]
        [ viewTitleInput form.titleValidationActive form.title
        , viewImagesInput form.images form.tooManyFilesError
        , viewDescriptionInput form.descriptionValidationActive form.description
        , viewPortionsInput form.portions
        , el [ Region.heading 2, Font.size Palette.xLarge, Font.semiBold ] (text "Instruktioner")
        , viewInstructionsEditor form.instructionsValidationActive form.instructions
        , viewValidationError form.instructionsValidationActive form.instructions instructionsValidator
        , el [ Region.heading 2, Font.size Palette.xLarge, Font.semiBold ] (text "Ingredienser")
        , viewIngredientsEditor form.ingredientsValidationActive form.ingredients
        , viewValidationError form.ingredientsValidationActive form.ingredients ingredientsValidator
        , viewTagsInput form.tagValidationActive form.newTagInput form.tags
        , viewValidationError
            (form.imagesValidationActive
                && (case form.formValidationStatus of
                        Invalid ->
                            True

                        Valid ->
                            True

                        NotActivated ->
                            False
                   )
            )
            form.images
            imagesValidator
        , viewSaveButton saving form.formValidationStatus
        ]


viewTitleInput : Bool -> String -> Element Msg
viewTitleInput validationActive title =
    column [ spacing 10, width fill ]
        [ Input.multiline
            ([ Font.size Palette.xxLarge
             , Font.semiBold
             , Border.rounded 2
             , Events.onLoseFocus BlurredTitle
             ]
                ++ errorBorder validationActive title titleValidator
            )
            { onChange = TitleChanged
            , text = title
            , placeholder = Just (Input.placeholder [] (el [] (text "Titel")))
            , label = Input.labelHidden "Titel"
            , spellcheck = False
            }
        , viewValidationError validationActive title titleValidator
        ]


icon : FeatherIcons.Icon -> Element Msg
icon =
    FeatherIcons.toHtml [] >> Element.html >> el []


viewImagesInput : Dict Int UploadStatus -> Bool -> Element Msg
viewImagesInput imagesDict tooManyError =
    let
        uploadButton =
            Input.button
                [ centerX
                , centerY
                , padding 10
                , Background.color Palette.green
                , Border.rounded 2
                , Font.color Palette.white
                ]
                { onPress = Just ImagesUploadClicked
                , label =
                    row [ spacing 10 ] [ icon FeatherIcons.upload, text "Ladda upp bilder" ]
                }
    in
    case Dict.toList imagesDict of
        [] ->
            el
                [ Border.color Palette.lightGrey
                , Border.width 1
                , Border.rounded 2
                , width fill
                , height (Element.px 400)
                ]
                uploadButton

        ( mainIdx, mainImage ) :: moreImages ->
            column [ width fill, height fill, spacing 10 ]
                [ el
                    [ width fill
                    , height (Element.px 400)
                    , Border.rounded 2
                    , imageBackground mainImage
                    ]
                    (viewUploadStatus mainIdx mainImage)
                , wrappedRow [ height fill, width fill, spacing 10 ]
                    (List.map
                        (\( idx, image ) ->
                            el
                                [ width (fill |> Element.minimum 150)
                                , height (fill |> Element.maximum 300 |> Element.minimum 200)
                                , Element.inFront (viewUploadStatus idx image)
                                ]
                                (Input.button
                                    [ width fill
                                    , height fill
                                    , Border.rounded 2
                                    , imageBackground image
                                    , mouseOver [ Border.glow Palette.lightGrey 3 ]
                                    , Region.description "Gör till huvudbild"
                                    , Html.Attributes.title "Gör till huvudbild" |> Element.htmlAttribute
                                    ]
                                    { onPress = Just (MakeMainImage idx), label = Element.none }
                                )
                        )
                        moreImages
                    )
                , row [ alignLeft, spacing 10 ]
                    [ uploadButton
                    , if tooManyError then
                        Element.paragraph
                            [ padding 10
                            , Border.rounded 2
                            , Border.width 1
                            , Border.color Palette.lightGrey
                            , Font.color Palette.red
                            , Font.regular
                            , Events.onClick DismissTooManyFilesError
                            , Element.pointer
                            , Html.Attributes.title "Klicka för att avfärda" |> Element.htmlAttribute
                            ]
                            [ text "Max 5 bilder får lov att laddas upp! 🚨" ]

                      else
                        Element.none
                    ]
                ]


imageBackground : UploadStatus -> Element.Attribute Msg
imageBackground status =
    let
        address =
            case status of
                UrlEncoding _ ->
                    Nothing

                InProgress _ base64Url _ ->
                    Just base64Url

                Failed _ base64Url _ ->
                    Just base64Url

                Done (Just base64Url) _ ->
                    Just base64Url

                Done Nothing { maybeUrl1600 } ->
                    maybeUrl1600
    in
    address
        |> Maybe.map Background.image
        |> Maybe.withDefault (Background.color Palette.charcoal)


viewUploadStatus : Int -> UploadStatus -> Element Msg
viewUploadStatus idx status =
    let
        button description action content =
            Input.button
                [ padding 10
                , Region.description description
                , Html.Attributes.title description |> Element.htmlAttribute
                ]
                { onPress = Just action, label = row [ spacing 10 ] content }

        removeButton content =
            button "Ta bort bild" (RemoveImage idx) content

        buttons =
            row [ alignBottom, alignRight, padding 5, Font.color Palette.white ]

        withMessage message content =
            column [ alignBottom, width fill, Background.color (Element.rgba255 0 0 0 0.65) ]
                [ Element.paragraph [ padding 15, Font.color Palette.white, Font.regular ] [ text message ]
                , buttons content
                ]
    in
    case status of
        UrlEncoding _ ->
            buttons [ removeButton [ icon FeatherIcons.x ] ]

        InProgress _ _ progress ->
            buttons [ removeButton [ icon FeatherIcons.x, text (String.fromInt (floor (100 * Http.fractionSent progress)) ++ " %") ] ]

        Failed file base64Url err ->
            withMessage ("Bilden kunde inte laddas upp. " ++ Tuple.first (Api.explain err))
                [ button "Försök igen" (ImageUrlEncoded idx file base64Url) [ icon FeatherIcons.rotateCw, text "Försök igen" ]
                , removeButton [ icon FeatherIcons.trash ]
                ]

        Done Nothing { maybeUrl1600 } ->
            if maybeUrl1600 == Nothing then
                withMessage "Bilden är uppladdad och syns när du har sparat." [ removeButton [ icon FeatherIcons.trash ] ]

            else
                buttons [ removeButton [ icon FeatherIcons.trash ] ]

        Done _ _ ->
            buttons [ removeButton [ icon FeatherIcons.trash ] ]


viewDescriptionInput : Bool -> String -> Element Msg
viewDescriptionInput validationActive description =
    column [ width fill, spacing 10 ]
        [ Input.multiline
            ([ height (fill |> Element.minimum 120 |> Element.maximum 240)
             , Border.rounded 2
             , Events.onLoseFocus BlurredDescription
             ]
                ++ errorBorder validationActive description descriptionValidator
            )
            { onChange = DescriptionChanged
            , text = description
            , placeholder = Just (Input.placeholder [] (el [] (text "Beskriv receptet med en trevlig introduktion...")))
            , label = Input.labelHidden "Beskrivning"
            , spellcheck = True
            }
        , viewValidationError validationActive description descriptionValidator
        ]


viewPortionsInput : Int -> Element Msg
viewPortionsInput portions =
    Input.slider
        [ Element.height (Element.px 30)

        -- Here is where we're creating/styling the "track"
        , Element.behindContent
            (Element.el
                [ Element.width Element.fill
                , Element.height (Element.px 2)
                , Element.centerY
                , Background.color Palette.grey
                , Border.rounded 2
                ]
                Element.none
            )
        ]
        { onChange = round >> PortionsChanged
        , label =
            Input.labelAbove []
                (text ("Portioner: " ++ String.fromInt portions))
        , min = 1
        , max = 75
        , step = Just 1
        , value = toFloat portions
        , thumb =
            Input.defaultThumb
        }


viewInstructionsEditor : Bool -> String -> Element Msg
viewInstructionsEditor validationActive instructions =
    let
        options =
            """
        {
            "toolbar": ["bold", "italic", "strikethrough", "heading-1", "heading-2", "|", "unordered-list", "link", "|", "preview", "|", "guide" ]
        }
        """
    in
    el ([ height fill, width fill ] ++ errorBorder validationActive instructions instructionsValidator)
        (Element.html
            (Html.node "easy-mde"
                [ Html.Attributes.id "instructions-editor"
                , Html.Attributes.attribute "label" "Instruktioner"
                , Html.Attributes.attribute "placeholder" "Fyll i instruktioner..."
                , Html.Attributes.attribute "options" options
                , Html.Attributes.attribute "initialValue" instructions
                , Html.Attributes.attribute "youtube" "true"
                , Html.Attributes.attribute "instagram" "true"
                ]
                []
            )
        )


viewIngredientsEditor : Bool -> String -> Element Msg
viewIngredientsEditor validationActive ingredients =
    let
        options =
            """
        {
            "toolbar": ["bold", "italic", "heading-2", "|", "unordered-list", "|", "preview", "|", "guide" ]
        }
        """
    in
    el ([ height fill, width fill ] ++ errorBorder validationActive ingredients ingredientsValidator)
        (Element.html
            (Html.node "easy-mde"
                [ Html.Attributes.id "ingredients-editor"
                , Html.Attributes.attribute "label" "Ingredienser"
                , Html.Attributes.attribute "placeholder" "En ingrediens per rad, till exempel 2 dl mjölk"
                , Html.Attributes.attribute "options" options
                , Html.Attributes.attribute "initialValue" ingredients
                ]
                []
            )
        )


viewTagsInput : Bool -> String -> List String -> Element Msg
viewTagsInput validationActive newTag tags =
    let
        plusIcon =
            FeatherIcons.plus |> FeatherIcons.toHtml [] |> Element.html
    in
    column [ width fill, spacing 10 ]
        [ row [ width (fill |> Element.maximum 400), spacing 10 ]
            [ Input.text [ Element.htmlAttribute (onEnter NewTagEntered), Border.rounded 2 ]
                { onChange = NewTagInputChanged
                , text = newTag
                , placeholder = Just (Input.placeholder [] (text "Ny tagg"))
                , label = Input.labelHidden "Ny tagg"
                }
            , Input.button
                [ Background.color Palette.green
                , padding 10
                , height fill
                , Border.rounded 2
                , Font.color Palette.white
                , Region.description "Lägg till taggen"
                ]
                { onPress = Just NewTagEntered, label = plusIcon }
            ]
        , viewValidationError validationActive newTag tagValidator
        , wrappedRow [ width fill, spacing 10 ]
            (List.map viewTag tags)
        ]


viewTag : String -> Element Msg
viewTag tag =
    el
        [ Background.color Palette.grey
        , Font.color Palette.white
        , Border.rounded 2
        , padding 10
        , Events.onClick (RemoveTag tag)
        , mouseOver [ alpha 0.5 ]
        , Html.Attributes.title "Ta bort tagg" |> Element.htmlAttribute
        , Element.pointer
        ]
        (text tag)


viewSaveButton : Bool -> ValidationStatus -> Element Msg
viewSaveButton saving status =
    let
        inactive label =
            Input.button
                [ Background.color Palette.grey, Border.rounded 2, padding 10, Font.color Palette.white ]
                { onPress = Nothing, label = text label }
    in
    case ( saving, status ) of
        ( True, _ ) ->
            inactive "Sparar..."

        ( False, Invalid ) ->
            inactive "Fyll i formuläret korrekt ⛔️"

        _ ->
            Input.button
                [ Background.color Palette.green, Border.rounded 2, padding 10, Font.color Palette.white ]
                { onPress = Just SubmitForm
                , label = text "Spara"
                }



-- UPDATE


type Msg
    = TitleChanged String
    | DescriptionChanged String
    | PortionsChanged Int
    | NewTagInputChanged String
    | NewTagEntered
    | RemoveTag String
    | SubmitForm
    | SubmitValidForm Encode.Value
    | PortMsgReceived Decode.Value
    | BlurredTitle
    | BlurredDescription
    | ImageUrlEncoded Int File Base64Url
    | ImageUploadComplete Int (Result Api.ServerError Recipe.UploadedImageUrl)
    | RemoveImage Int
    | MakeMainImage Int
    | GotImageUploadProgress Int Http.Progress
    | ImagesUploadClicked
    | ImagesSelected File (List File)
    | DismissTooManyFilesError


portMsg : Decode.Value -> Msg
portMsg =
    PortMsgReceived


update : Msg -> Model -> ( Model, Cmd Msg )
update msg ({ form } as model) =
    let
        updateForm : (RecipeForm -> RecipeForm) -> Model
        updateForm f =
            let
                newModel =
                    { model | form = f model.form }

                newForm =
                    newModel.form

                validity =
                    case validator newModel.form of
                        Ok _ ->
                            Valid

                        Err _ ->
                            Invalid
            in
            case model.form.formValidationStatus of
                Invalid ->
                    { newModel | form = { newForm | formValidationStatus = validity } }

                Valid ->
                    { newModel | form = { newForm | formValidationStatus = validity } }

                NotActivated ->
                    { newModel | form = newForm }
    in
    case msg of
        TitleChanged title ->
            ( updateForm (\f -> { f | title = title })
            , Cmd.none
            )

        BlurredTitle ->
            ( updateForm (\f -> { f | titleValidationActive = True })
            , Cmd.none
            )

        BlurredDescription ->
            ( updateForm (\f -> { f | descriptionValidationActive = True })
            , Cmd.none
            )

        DescriptionChanged description ->
            ( updateForm (\f -> { f | description = description })
            , Cmd.none
            )

        PortionsChanged portions ->
            ( updateForm (\f -> { f | portions = portions })
            , Cmd.none
            )

        NewTagInputChanged newTag ->
            ( updateForm (\f -> { f | newTagInput = newTag })
            , Cmd.none
            )

        NewTagEntered ->
            ( updateForm
                (\f ->
                    case validateSingle f.newTagInput tagValidator of
                        Ok verifiedTag ->
                            let
                                newTagList =
                                    if List.member verifiedTag f.tags then
                                        f.tags

                                    else
                                        List.append f.tags [ verifiedTag ]
                            in
                            { f | newTagInput = "", tags = newTagList, tagValidationActive = False }

                        Err _ ->
                            { f | tagValidationActive = True }
                )
            , Cmd.none
            )

        RemoveTag tag ->
            ( updateForm (\f -> { f | tags = List.filter (\t -> t /= tag) f.tags }), Cmd.none )

        ImagesUploadClicked ->
            ( updateForm (\f -> { f | imagesValidationActive = True })
            , Select.files [ "image/jpeg", "image/png" ] ImagesSelected
            )

        ImagesSelected file moreFiles ->
            let
                idx =
                    -- The highest numbered key
                    Dict.foldl (\k _ i -> max k i) 0 form.images + 1

                urlCmd i f =
                    Task.perform (ImageUrlEncoded i f) (File.toUrl f)

                cmds =
                    urlCmd idx file
                        :: List.indexedMap (\i f -> urlCmd (i + idx + 1) f) moreFiles

                newFilesDict =
                    (file :: moreFiles)
                        |> List.indexedMap (\i f -> ( i + idx, UrlEncoding f ))
                        |> Dict.fromList
            in
            if Dict.size form.images + List.length moreFiles + 1 > 5 then
                ( updateForm (\f -> { f | tooManyFilesError = True }), Cmd.none )

            else
                ( updateForm
                    (\f ->
                        { f
                            | images = Dict.union f.images newFilesDict
                            , imagesValidationActive = True
                            , tooManyFilesError = False
                        }
                    )
                , Cmd.batch cmds
                )

        ImageUrlEncoded idx file base64Url ->
            ( updateForm (\f -> { f | images = Dict.update idx (Maybe.map (\_ -> InProgress file base64Url { size = 100, sent = 0 })) f.images })
            , Recipe.uploadImage idx file (ImageUploadComplete idx)
            )

        GotImageUploadProgress idx progress ->
            case progress of
                Http.Sending sending ->
                    ( updateForm
                        (\f ->
                            { f
                                | images =
                                    Dict.update idx
                                        (Maybe.map
                                            (\image ->
                                                case image of
                                                    InProgress file base64Url _ ->
                                                        InProgress file base64Url sending

                                                    x ->
                                                        x
                                            )
                                        )
                                        f.images
                            }
                        )
                    , Cmd.none
                    )

                Http.Receiving _ ->
                    ( model, Cmd.none )

        ImageUploadComplete idx (Ok (Recipe.ImageUrl url)) ->
            let
                updateImageDict =
                    Maybe.map
                        (\p ->
                            case p of
                                InProgress _ base64Url _ ->
                                    Done (Just base64Url) { url = url, maybeUrl1600 = Nothing }

                                x ->
                                    -- TODO: handle debug
                                    -- Debug.log ("ImageUploadComplete while not being InProgress!" ++ Debug.toString x)
                                    -- Should never happen: it can't be done twice!
                                    x
                        )
            in
            ( updateForm (\f -> { f | images = Dict.update idx updateImageDict f.images })
            , Cmd.none
            )

        ImageUploadComplete idx (Err err) ->
            let
                fail status =
                    case status of
                        InProgress file base64Url _ ->
                            Failed file base64Url err

                        other ->
                            other
            in
            ( updateForm (\f -> { f | images = Dict.update idx (Maybe.map fail) f.images })
            , Cmd.none
            )

        RemoveImage idx ->
            ( updateForm (\f -> { f | images = Dict.remove idx f.images }), Http.cancel ("image" ++ String.fromInt idx) )

        MakeMainImage idx ->
            let
                swapWithMain : Int -> Dict Int a -> Dict Int a
                swapWithMain i dict =
                    case ( Dict.get i dict, Dict.toList dict ) of
                        ( Just newMain, ( k, oldMain ) :: _ ) ->
                            dict
                                |> Dict.insert i oldMain
                                |> Dict.insert k newMain

                        _ ->
                            dict
            in
            ( updateForm (\f -> { f | images = swapWithMain idx f.images }), Cmd.none )

        DismissTooManyFilesError ->
            ( updateForm (\f -> { f | tooManyFilesError = False }), Cmd.none )

        SubmitForm ->
            let
                -- a tag that's written but not added yet
                withLastTag =
                    if String.trim form.newTagInput == "" then
                        form

                    else
                        update NewTagEntered model |> Tuple.first |> .form

                activatedModel valid =
                    { model
                        | form =
                            { withLastTag
                                | titleValidationActive = True
                                , descriptionValidationActive = True
                                , instructionsValidationActive = True
                                , ingredientsValidationActive = True
                                , imagesValidationActive = True
                                , formValidationStatus = valid
                            }
                    }
            in
            case validator withLastTag of
                Ok verifiedForm ->
                    ( activatedModel Valid
                    , submitForm verifiedForm
                    )

                Err _ ->
                    -- TODO: handle debug
                    -- Debug.log ("error" ++ Debug.toString err)
                    ( activatedModel Invalid
                    , Cmd.none
                    )

        SubmitValidForm _ ->
            -- Editor deals with this
            ( model, Cmd.none )

        PortMsgReceived m ->
            case Decode.decodeValue portMsgDecoder m of
                Err _ ->
                    -- TODO: handle debug
                    -- Debug.log (Decode.errorToString err)
                    ( model, Cmd.none )

                Ok (InstructionsChange value) ->
                    ( updateForm (\f -> { f | instructions = value }), Cmd.none )

                Ok (IngredientsChange value) ->
                    ( updateForm (\f -> { f | ingredients = value }), Cmd.none )

                Ok IngredientsBlur ->
                    ( updateForm (\f -> { f | ingredientsValidationActive = True }), Cmd.none )

                Ok InstructionsBlur ->
                    ( updateForm (\f -> { f | instructionsValidationActive = True }), Cmd.none )


submitForm : VerifiedForm -> Cmd Msg
submitForm verifiedForm =
    case toJson verifiedForm of
        Just jsonForm ->
            Task.succeed (SubmitValidForm jsonForm) |> Task.perform identity

        Nothing ->
            Cmd.none


type PortMsg
    = InstructionsChange String
    | IngredientsChange String
    | IngredientsBlur
    | InstructionsBlur


portMsgDecoder : Decode.Decoder PortMsg
portMsgDecoder =
    Decode.field "type" Decode.string |> Decode.andThen typeDecoder


typeDecoder : String -> Decode.Decoder PortMsg
typeDecoder t =
    case t of
        "change" ->
            Decode.field "id" Decode.string |> Decode.andThen changeDecoder

        "blur" ->
            Decode.field "id" Decode.string |> Decode.andThen blurDecoder

        _ ->
            Decode.fail ("trying to decode port message, but " ++ t ++ "is not supported")


blurDecoder : String -> Decode.Decoder PortMsg
blurDecoder id =
    case id of
        "ingredients-editor" ->
            Decode.succeed IngredientsBlur

        "instructions-editor" ->
            Decode.succeed InstructionsBlur

        _ ->
            Decode.fail ("trying to decode blur message, but " ++ id ++ " is not supported")


changeDecoder : String -> Decode.Decoder PortMsg
changeDecoder id =
    case id of
        "ingredients-editor" ->
            Decode.map IngredientsChange
                (Decode.field "value" Decode.string)

        "instructions-editor" ->
            Decode.map InstructionsChange
                (Decode.field "value" Decode.string)

        _ ->
            Decode.fail ("trying to decode change message, but " ++ id ++ " is not supported")



{--
  - Validation
  --}


type alias VerifiedForm =
    { title : String
    , description : String
    , portions : Int
    , instructions : String
    , ingredients : String
    , tags : List String
    , images : Dict Int UploadStatus
    }


validator : Verify.Validator String RecipeForm VerifiedForm
validator =
    Verify.validate VerifiedForm
        |> Verify.verify .title titleValidator
        |> Verify.verify .description descriptionValidator
        |> Verify.keep .portions
        |> Verify.verify .instructions instructionsValidator
        |> Verify.verify .ingredients ingredientsValidator
        -- Verification of tags on input
        |> Verify.keep .tags
        |> Verify.verify .images imagesValidator


trim : Verify.Validator error String String
trim input =
    Ok (String.trim input)


imagesValidator : Verify.Validator String (Dict Int UploadStatus) (Dict Int UploadStatus)
imagesValidator input =
    let
        problem status =
            case status of
                Done _ _ ->
                    Nothing

                Failed _ _ _ ->
                    Just "En bild kunde inte laddas upp. Försök igen eller ta bort den 🙏"

                _ ->
                    Just "Du måste vänta tills bilden laddats upp innan du kan spara ⌛️"
    in
    case List.filterMap problem (Dict.values input) of
        [] ->
            Ok input

        message :: _ ->
            Verify.fail message input


titleValidator : Verify.Validator String String String
titleValidator =
    trim
        |> Verify.compose
            (String.Verify.notBlank "Fyll i titeln på receptet 🙏")
        |> Verify.compose
            (String.Verify.minLength 3 "Titeln måste vara minst 3 tecken lång 👮\u{200D}♀️")
        |> Verify.compose (String.Verify.maxLength 100 "Titeln får innehålla max 100 tecken 🚫")


descriptionValidator : Verify.Validator String String String
descriptionValidator =
    trim
        |> Verify.compose (String.Verify.maxLength 700 "Använd en kortare beskrivning 🙏")


ingredientsMarkdownValidator : Verify.Validator String String String
ingredientsMarkdownValidator input =
    let
        list =
            Markdown.linesToList input
    in
    if Markdown.onlyListAndHeading list then
        Ok list

    else
        Verify.fail "Skriv en ingrediens per rad. En rad som slutar med kolon blir en rubrik ❤️" input


instructionsMarkdownValidator : Verify.Validator String String String
instructionsMarkdownValidator input =
    Markdown.parsingErrors input
        |> Maybe.map (\e -> Verify.fail ("Det gick inte att parsa denna text korrekt, felet som uppstod var:\n" ++ e) input)
        |> Maybe.withDefault (Ok input)


instructionsValidator : Verify.Validator String String String
instructionsValidator =
    trim
        |> Verify.compose
            (String.Verify.notBlank "Vänligen beskriv hur man tillagar detta recept ❤️")
        |> Verify.compose
            (String.Verify.minLength 5 "Beskriv hur man tillagar detta recept med minst 5 tecken ☝")
        |> Verify.compose
            (String.Verify.maxLength 4000 "Skriv inte en hel roman här tack! ⛔️")
        |> Verify.compose
            instructionsMarkdownValidator


ingredientsValidator : Verify.Validator String String String
ingredientsValidator =
    trim
        |> Verify.compose
            (String.Verify.notBlank "Vänligen lista ingredienserna i detta recept 🙏")
        |> Verify.compose
            (String.Verify.minLength 3 "Vänligen inkludera minst en ingrediens, annars blir det svårt! 😉")
        |> Verify.compose
            (String.Verify.maxLength 4000 "Skriv inte en hel roman här tack! ⛔️")
        |> Verify.compose
            ingredientsMarkdownValidator


tagValidator : Verify.Validator String String String
tagValidator =
    trim
        |> Verify.compose
            (String.Verify.notBlank "Taggen får inte vara tom! ⚠️")
        |> Verify.compose
            (String.Verify.maxLength 32 "Taggar bör vara korta och koncisa! ⚡️")


toJson : VerifiedForm -> Maybe Encode.Value
toJson form =
    let
        maybeAddDescription description =
            case description of
                "" ->
                    [ ( "description", Encode.null ) ]

                descr ->
                    [ ( "description", Encode.string descr ) ]

        imagesEncoder : Dict Int UploadStatus -> Encode.Value
        imagesEncoder =
            Dict.map
                (\_ imageStatus ->
                    case imageStatus of
                        Done _ { url } ->
                            Encode.object [ ( "url", Encode.string url ) ]

                        _ ->
                            -- imagesValidator will ensure this never happens
                            Encode.null
                )
                >> Dict.values
                >> Encode.list identity
    in
    Just
        (Encode.object <|
            ([ ( "title", Encode.string form.title )
             , ( "instructions", Encode.string form.instructions )
             , ( "portions", Encode.int form.portions )
             , ( "ingredients", Encode.string form.ingredients )
             , ( "tags", Encode.set Encode.string <| Set.fromList form.tags )
             , ( "images", imagesEncoder form.images )
             ]
                ++ maybeAddDescription form.description
            )
        )
