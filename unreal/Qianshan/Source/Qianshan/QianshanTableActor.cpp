#include "QianshanTableActor.h"

#include "Components/StaticMeshComponent.h"
#include "UObject/ConstructorHelpers.h"

AQianshanTableActor::AQianshanTableActor()
{
    PrimaryActorTick.bCanEverTick = false;

    TableMesh = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("TableMesh"));
    RootComponent = TableMesh;
    TableMesh->SetCollisionEnabled(ECollisionEnabled::NoCollision);
    TableMesh->SetRelativeScale3D(FVector(7.2, 7.2, 0.4));

    static ConstructorHelpers::FObjectFinder<UStaticMesh> CubeMesh(
        TEXT("/Engine/BasicShapes/Cube.Cube"));
    if (CubeMesh.Succeeded())
    {
        TableMesh->SetStaticMesh(CubeMesh.Object);
    }
}
