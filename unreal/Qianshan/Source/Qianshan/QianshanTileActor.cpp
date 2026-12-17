#include "QianshanTileActor.h"

#include "Components/StaticMeshComponent.h"
#include "UObject/ConstructorHelpers.h"

AQianshanTileActor::AQianshanTileActor()
{
    PrimaryActorTick.bCanEverTick = false;

    TileMesh = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("TileMesh"));
    RootComponent = TileMesh;
    TileMesh->SetRelativeScale3D(FVector(0.55, 0.32, 0.18));
    TileMesh->SetCollisionEnabled(ECollisionEnabled::QueryOnly);
    TileMesh->SetCollisionResponseToAllChannels(ECR_Ignore);
    TileMesh->SetCollisionResponseToChannel(ECC_Visibility, ECR_Block);

    static ConstructorHelpers::FObjectFinder<UStaticMesh> CubeMesh(
        TEXT("/Engine/BasicShapes/Cube.Cube"));
    if (CubeMesh.Succeeded())
    {
        TileMesh->SetStaticMesh(CubeMesh.Object);
    }
}

void AQianshanTileActor::NotifyActorOnClicked(FKey ButtonPressed)
{
    Super::NotifyActorOnClicked(ButtonPressed);
    ToggleSelected();
}

void AQianshanTileActor::NotifyActorOnInputTouchBegin(ETouchIndex::Type FingerIndex)
{
    Super::NotifyActorOnInputTouchBegin(FingerIndex);
    ToggleSelected();
}

void AQianshanTileActor::ToggleSelected()
{
    if (!bSelected)
    {
        RestLocation = GetActorLocation();
    }

    bSelected = !bSelected;
    SetActorLocation(RestLocation + FVector(0.0, 0.0, bSelected ? 18.0 : 0.0));
}
