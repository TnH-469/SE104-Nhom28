FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src
COPY AnhKim.csproj .
RUN dotnet restore
COPY src src
COPY wwwroot wwwroot
RUN dotnet publish --no-restore -c Release -o /publish

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /publish .
COPY database database
USER app
EXPOSE 8080
ENTRYPOINT ["dotnet", "AnhKim.dll"]
